"""App Store Connect API client (iOS and macOS versions of one app).

Adapted from the Waymotion release tool.

Standard library only. Tokens are signed with the `openssl` CLI that ships with
macOS, so the tool needs no pip installs.
"""
import base64
import json
import os
import subprocess
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request


class StoreError(Exception):
    def __init__(self, message, status=None, body=None):
        super().__init__(message)
        self.status = status
        self.body = body or ""


def _b64url(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def _openssl_sign(key_pem, data):
    # openssl needs the key in a file; keep it private and short-lived.
    fd, path = tempfile.mkstemp(suffix=".pem")
    try:
        with os.fdopen(fd, "w") as f:
            f.write(key_pem)
        out = subprocess.run(
            ["openssl", "dgst", "-sha256", "-sign", path],
            input=data, capture_output=True, check=True,
        )
        return out.stdout
    finally:
        os.remove(path)


def _der_to_raw(der, size=32):
    # ES256 JWTs want r||s, openssl emits DER: SEQUENCE { INTEGER r, INTEGER s }.
    i = 2 if der[1] < 0x80 else 2 + (der[1] & 0x7F)
    raw = b""
    for _ in range(2):
        length = der[i + 1]
        raw += der[i + 2:i + 2 + length].lstrip(b"\0").rjust(size, b"\0")
        i += 2 + length
    return raw


def _jwt(header, payload, key_pem, es256):
    signing_input = (_b64url(json.dumps(header).encode()) + "." +
                     _b64url(json.dumps(payload).encode())).encode()
    sig = _openssl_sign(key_pem, signing_input)
    if es256:
        sig = _der_to_raw(sig)
    return signing_input.decode() + "." + _b64url(sig)


def _error_detail(text):
    try:
        body = json.loads(text)
    except ValueError:
        return text[:300]
    if "errors" in body:  # App Store Connect
        return "; ".join(e.get("detail") or e.get("title", "") for e in body["errors"])
    return text[:300]


TRANSIENT = (429, 500, 502, 503, 504)


def http(method, url, token=None, body=None, content_type="application/json",
         timeout=120, retries=3):
    """JSON request with retry on transient failures (both stores have flaky days)."""
    if body is None or isinstance(body, bytes):
        data = body
    else:
        data = json.dumps(body).encode()
    for attempt in range(retries + 1):
        req = urllib.request.Request(url, data=data, method=method)
        if token:
            req.add_header("Authorization", "Bearer " + token)
        if data is not None:
            req.add_header("Content-Type", content_type)
        try:
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                raw = resp.read()
                return json.loads(raw) if raw else {}
        except urllib.error.HTTPError as e:
            text = e.read().decode(errors="replace")
            if e.code in TRANSIENT and attempt < retries:
                time.sleep(2 ** (attempt + 1))
                continue
            raise StoreError("%s (HTTP %d)" % (_error_detail(text), e.code), e.code, text)
        except (urllib.error.URLError, TimeoutError, ConnectionError) as e:
            if attempt < retries:
                time.sleep(2 ** (attempt + 1))
                continue
            raise StoreError("network error: %s" % e)


# ------------------------------------------------------------ App Store Connect

LIVE = {"READY_FOR_SALE", "READY_FOR_DISTRIBUTION"}
EDITABLE = {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED",
            "METADATA_REJECTED", "INVALID_BINARY", "READY_FOR_REVIEW"}
# Submitted or approved but not out yet: nothing can be edited, no new version can start.
LOCKED = {"WAITING_FOR_REVIEW", "IN_REVIEW", "PENDING_APPLE_RELEASE",
          "PENDING_DEVELOPER_RELEASE", "PROCESSING_FOR_DISTRIBUTION", "ACCEPTED",
          "WAITING_FOR_EXPORT_COMPLIANCE", "PROCESSING_FOR_APP_STORE"}

# Our platform names to App Store Connect's.
PLATFORMS = {"ios": "IOS", "mac": "MAC_OS"}


class AppStore:
    """One app record with an iOS and a macOS platform. Every call takes the platform."""
    API = "https://api.appstoreconnect.apple.com/v1/"

    def __init__(self, key_id, issuer_id, key_path, bundle_id):
        self.key_id = key_id
        self.issuer_id = issuer_id
        self.key_path = os.path.expanduser(key_path)
        with open(self.key_path) as f:
            self.key = f.read()
        self.bundle_id = bundle_id
        self._token = None
        self._token_exp = 0
        self._app_id = None

    def token(self):
        if self._token and time.time() < self._token_exp - 60:
            return self._token
        now = int(time.time())
        self._token = _jwt(
            {"alg": "ES256", "kid": self.key_id, "typ": "JWT"},
            {"iss": self.issuer_id, "iat": now, "exp": now + 1200,
             "aud": "appstoreconnect-v1"},
            self.key, es256=True,
        )
        self._token_exp = now + 1200
        return self._token

    def _call(self, method, path, body=None, **kw):
        return http(method, self.API + path, self.token(), body, **kw)

    def app_id(self):
        if not self._app_id:
            q = urllib.parse.urlencode({"filter[bundleId]": self.bundle_id})
            apps = self._call("GET", "apps?" + q)["data"]
            if not apps:
                raise StoreError("No app with bundle id %s in App Store Connect" % self.bundle_id)
            self._app_id = apps[0]["id"]
        return self._app_id

    @staticmethod
    def _state(version):
        a = version["attributes"]
        return a.get("appVersionState") or a.get("appStoreState")

    def versions(self, platform):
        """Newest first. Ordered by creation, not by number: store versions aren't monotonic."""
        q = urllib.parse.urlencode({"filter[platform]": PLATFORMS[platform], "limit": 50})
        data = self._call("GET", "apps/%s/appStoreVersions?%s" % (self.app_id(), q))["data"]
        versions = [{"id": v["id"], "version": v["attributes"]["versionString"],
                     "state": self._state(v), "created": v["attributes"].get("createdDate", "")}
                    for v in data]
        return sorted(versions, key=lambda v: v["created"], reverse=True)

    def status(self, platform):
        q = urllib.parse.urlencode({"filter[app]": self.app_id(), "sort": "-uploadedDate",
                                    "filter[preReleaseVersion.platform]": PLATFORMS[platform],
                                    "limit": 50, "fields[builds]": "version"})
        builds = self._call("GET", "builds?" + q)["data"]
        numbers = [int(b["attributes"]["version"]) for b in builds
                   if b["attributes"]["version"].isdigit()]
        return {"versions": self.versions(platform), "max_build": max(numbers) if numbers else 0}

    def find_build(self, platform, version, build):
        q = urllib.parse.urlencode({
            "filter[app]": self.app_id(), "filter[version]": str(build),
            "filter[preReleaseVersion.version]": version,
            "filter[preReleaseVersion.platform]": PLATFORMS[platform], "limit": 1,
        })
        data = self._call("GET", "builds?" + q)["data"]
        if not data:
            return None
        return {"id": data[0]["id"], "state": data[0]["attributes"]["processingState"]}

    def ensure_version(self, platform, version, log=print):
        """Returns the id of the editable App Store version, creating or renaming it as needed."""
        for v in self.versions(platform):
            if v["state"] in EDITABLE:
                if v["version"] != version:
                    self._call("PATCH", "appStoreVersions/" + v["id"], {"data": {
                        "type": "appStoreVersions", "id": v["id"],
                        "attributes": {"versionString": version}}})
                    log("Renamed editable version %s to %s" % (v["version"], version))
                else:
                    log("Using existing version %s (%s)" % (version, v["state"]))
                return v["id"]
        created = self._call("POST", "appStoreVersions", {"data": {
            "type": "appStoreVersions",
            "attributes": {"platform": PLATFORMS[platform], "versionString": version},
            "relationships": {"app": {"data": {"type": "apps", "id": self.app_id()}}}}})
        log("Created version %s" % version)
        return created["data"]["id"]

    def set_whats_new(self, version_id, notes, log=print):
        """notes: {"en": "...", "de": "..."}. Matches by language prefix, so "pt" covers pt-BR.

        Each language is updated on its own: Apple sometimes refuses one locale
        (409 STATE_ERROR) while accepting the rest, so one failure must not hide the others.
        """
        locs = self._call("GET", "appStoreVersions/%s/appStoreVersionLocalizations?limit=50"
                          % version_id)["data"]
        failed, done = [], []
        for loc in locs:
            locale = loc["attributes"]["locale"]
            text = notes.get(locale.split("-")[0].lower())
            if not text:
                continue
            try:
                self._call("PATCH", "appStoreVersionLocalizations/" + loc["id"], {"data": {
                    "type": "appStoreVersionLocalizations", "id": loc["id"],
                    "attributes": {"whatsNew": text}}})
                done.append(locale)
            except StoreError as e:
                failed.append("%s: %s" % (locale, e))
        log("What's New set for %s" % ", ".join(done))
        missing = sorted(set(notes) - {l.split("-")[0].lower() for l in done}
                         - {f.split(":")[0].split("-")[0].lower() for f in failed})
        if missing:
            log("Not on this version in App Store Connect, skipped: %s" % ", ".join(missing))
        if failed:
            raise StoreError("What's New failed for " + "; ".join(failed))

    def attach_build(self, version_id, build_id):
        self._call("PATCH", "appStoreVersions/%s/relationships/build" % version_id,
                   {"data": {"type": "builds", "id": build_id}})
