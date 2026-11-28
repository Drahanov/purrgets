"""Local release page for Purrgets: checks, tests, What's New, build and upload,
for the iPhone and the Mac (one app record in App Store Connect, two platforms).

Run through `scripts/release`. Serves http://127.0.0.1:<port> and nothing else;
every store action goes through stores.py, every build through xcodebuild.
Adapted from the Waymotion release tool (travel-animator/scripts/release_tool).
"""
import concurrent.futures
import datetime
import hashlib
import json
import os
import plistlib
import re
import shutil
import subprocess
import sys
import threading
import time
import traceback
import webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from stores import EDITABLE, LIVE, LOCKED, AppStore, StoreError  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(ROOT, "build", "release")
NOTES_DIR = os.path.join(ROOT, "release-notes")
APPLE = os.path.join(ROOT, "apple")
PROJECT_YML = "apple/project.yml"

# Keys live outside the repo; override any of these from the environment.
# Same Apple team as Waymotion (P32V7GWGCS), so its team API key works here too.
ASC_KEY_ID = os.environ.get("ASC_KEY_ID", "F7BJ4NXA9K")
ASC_ISSUER_ID = os.environ.get("ASC_ISSUER_ID", "606a0516-969b-412f-95e9-8c8c2de943fd")
ASC_KEY_PATH = os.environ.get(
    "ASC_KEY_PATH", "~/Documents/Waymotion/StoreUploadP8/AuthKey_%s.p8" % ASC_KEY_ID)
JAVA_HOME = "/Applications/Android Studio.app/Contents/jbr/Contents/Home"

BUNDLE_ID = "com.drahanov.purrgets"
TEAM = "P32V7GWGCS"
SCHEMES = {"ios": ("PurrgetsiOS", "generic/platform=iOS"), "mac": ("PurrgetsMac", "generic/platform=macOS")}
NAMES = {"ios": "iOS", "mac": "Mac"}

# Apple raises the minimum Xcode each spring. Bump this when it does.
MIN_XCODE = 26
APPLE_NOTES_LIMIT = 4000

# The listing is English only for now; add ("de", "Deutsch") etc. when it isn't.
LANGS = [("en", "English")]

STORE_CACHE_SECONDS = 60


# ------------------------------------------------------------------ project

def read(path):
    with open(os.path.join(ROOT, path)) as f:
        return f.read()


def git(*args, check=True):
    out = subprocess.run(["git"] + list(args), cwd=ROOT, capture_output=True, text=True)
    if check and out.returncode != 0:
        raise RuntimeError(out.stderr.strip() or "git %s failed" % args[0])
    return out.stdout.strip()


def project():
    """One version and build number for both apps, from apple/project.yml (XcodeGen)."""
    yml = read(PROJECT_YML)
    return {
        "version": re.search(r'MARKETING_VERSION: "([^"]+)"', yml).group(1),
        "build": int(re.search(r'CURRENT_PROJECT_VERSION: "(\d+)"', yml).group(1)),
        "encryption_answered": "ITSAppUsesNonExemptEncryption: false" in yml,
    }


def git_info():
    # Not through git(): stripping would eat the status column of the first line.
    porcelain = subprocess.run(["git", "status", "--porcelain"], cwd=ROOT,
                               capture_output=True, text=True).stdout
    dirty = [l[3:] for l in porcelain.splitlines() if not l[3:].startswith("release-notes/")]
    return {"branch": git("rev-parse", "--abbrev-ref", "HEAD"),
            "sha": git("rev-parse", "--short", "HEAD"), "dirty": dirty}


def source_fingerprint():
    """Commit + uncommitted changes, so a re-run reuses a build only if the code is identical."""
    h = hashlib.sha1(git("rev-parse", "HEAD").encode())
    ignored = ("release-notes/", "scripts/release")
    h.update(subprocess.run(["git", "diff", "HEAD", "--", ".", ":!release-notes",
                             ":!scripts/release", ":!scripts/release_tool"],
                            cwd=ROOT, capture_output=True).stdout)
    for path in git("ls-files", "--others", "--exclude-standard").splitlines():
        if not path.startswith(ignored) and os.path.isfile(os.path.join(ROOT, path)):
            h.update(path.encode())
            with open(os.path.join(ROOT, path), "rb") as f:
                h.update(f.read())
    return h.hexdigest()[:10]


def xcode_major():
    try:
        out = subprocess.run(["xcodebuild", "-version"], capture_output=True, text=True).stdout
        return int(re.search(r"Xcode (\d+)", out).group(1)), out.splitlines()[0]
    except Exception:
        return 0, "Xcode not found"


def load_notes():
    notes = {}
    for code, _ in LANGS:
        path = os.path.join(NOTES_DIR, code + ".txt")
        notes[code] = open(path).read().strip() if os.path.exists(path) else ""
    return notes


def save_note(code, text):
    os.makedirs(NOTES_DIR, exist_ok=True)
    with open(os.path.join(NOTES_DIR, code + ".txt"), "w") as f:
        f.write(text.strip() + "\n")


def last_tag(prefix):
    tags = git("tag", "--list", prefix + "-*", "--sort=-creatordate").splitlines()
    return tags[0] if tags else None


def notes_at(tag):
    out = subprocess.run(["git", "show", "%s:release-notes/en.txt" % tag], cwd=ROOT,
                         capture_output=True, text=True)
    return out.stdout.strip() if out.returncode == 0 else None


def bump_last(version):
    parts = version.split(".")
    parts[-1] = str(int(parts[-1]) + 1) if parts[-1].isdigit() else parts[-1] + ".1"
    return ".".join(parts)


# ------------------------------------------------------------------- stores

_asc = None
_cache = {}
_cache_lock = threading.Lock()


def asc():
    global _asc
    if _asc is None:
        _asc = AppStore(ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH, BUNDLE_ID)
    return _asc


def store_status(fresh=False):
    """Both platforms in parallel, cached briefly so typing in the page stays snappy."""
    with _cache_lock:
        if not fresh and _cache and time.time() - _cache["at"] < STORE_CACHE_SECONDS:
            return _cache["data"]

    def safe(platform):
        try:
            return {"ok": True, **asc().status(platform)}
        except Exception as e:  # shown in the page as a failed check
            return {"ok": False, "error": str(e)}

    with concurrent.futures.ThreadPoolExecutor(2) as pool:
        futures = {p: pool.submit(safe, p) for p in SCHEMES}
        data = {p: f.result() for p, f in futures.items()}
    with _cache_lock:
        _cache.update(at=time.time(), data=data)
    return data


# ------------------------------------------------------------------- checks

def check(platform, level, title, detail=""):
    return {"platform": platform, "level": level, "title": title, "detail": detail}


def build_checks(proj, gitinfo, stores, notes):
    out = []
    version, build = proj["version"], proj["build"]
    for plat, name in NAMES.items():
        s = stores[plat]
        if not s["ok"]:
            out.append(check(plat, "error", "App Store Connect (%s)" % name, s["error"]))
            continue
        out.append(check(plat, "ok", "App Store Connect key", ASC_KEY_ID))
        if build <= s["max_build"]:
            out.append(check(plat, "error", "Build %d is already used on %s" % (build, name),
                             "App Store Connect has up to %d. Press Bump." % s["max_build"]))
        else:
            out.append(check(plat, "ok", "Build %d is free" % build,
                             "%s has up to %d" % (name, s["max_build"])))
        versions = s["versions"]
        locked = [v for v in versions if v["state"] in LOCKED]
        editable = [v for v in versions if v["state"] in EDITABLE]
        taken = [v for v in versions if v["version"] == version and v["state"] not in EDITABLE]
        if locked:
            v = locked[0]
            out.append(check(plat, "error", "%s %s is %s" % (name, v["version"], human(v["state"])),
                             "Nothing can change until it's released or you cancel it in "
                             "App Store Connect"))
        elif taken:
            out.append(check(plat, "error", "%s version %s already exists" % (name, version),
                             "It's %s. Press Bump for a higher version." % human(taken[0]["state"])))
        elif editable and editable[0]["version"] != version:
            out.append(check(plat, "warn", "%s version %s will be renamed to %s"
                             % (name, editable[0]["version"], version),
                             "App Store Connect allows one draft version at a time"))
        elif editable:
            out.append(check(plat, "ok", "%s version %s" % (name, version),
                             "Reusing the draft in App Store Connect"))
        else:
            out.append(check(plat, "ok", "%s version %s" % (name, version), "Will be created"))

    major, label = xcode_major()
    if major < MIN_XCODE:
        out.append(check("both", "error", label, "Apple requires Xcode %d or newer" % MIN_XCODE))
    else:
        out.append(check("both", "ok", label))
    if proj["encryption_answered"]:
        out.append(check("both", "ok", "Export compliance answered",
                         "ITSAppUsesNonExemptEncryption = NO"))
    else:
        out.append(check("both", "warn", "Export compliance not set",
                         "App Store Connect will ask about encryption for this build"))
    if not os.path.exists(os.path.expanduser(ASC_KEY_PATH)):
        out.append(check("both", "error", "App Store Connect key file not found", ASC_KEY_PATH))
    if not shutil.which("xcodegen"):
        out.append(check("both", "error", "XcodeGen not found", "brew install xcodegen"))

    empty = [name for code, name in LANGS if not notes[code]]
    if empty:
        out.append(check("both", "error", "What's New is missing", ", ".join(empty)))
    else:
        out.append(check("both", "ok", "What's New written"))
    for plat in NAMES:
        tag = last_tag(plat)
        if tag and notes["en"] and notes_at(tag) == notes["en"]:
            out.append(check(plat, "warn", "What's New is the same as %s" % tag,
                             "Did you forget to update it?"))
    if gitinfo["dirty"]:
        out.append(check("both", "warn", "%d uncommitted files" % len(gitinfo["dirty"]),
                         "They'll be in the build: " + ", ".join(gitinfo["dirty"][:4])
                         + ("…" if len(gitinfo["dirty"]) > 4 else "")))
    return out


def human(state):
    return state.replace("_", " ").lower()


def state(fresh=False):
    proj, gitinfo, notes = project(), git_info(), load_notes()
    stores = store_status(fresh)
    live = {p: next((v["version"] for v in stores[p].get("versions", []) if v["state"] in LIVE), None)
            for p in SCHEMES}
    return {
        "project": proj, "git": gitinfo, "notes": notes, "langs": LANGS,
        "limits": {"apple": APPLE_NOTES_LIMIT},
        "stores": {p: {"ok": stores[p]["ok"], "live": live[p], "max_build": stores[p].get("max_build")}
                   for p in SCHEMES},
        "checks": build_checks(proj, gitinfo, stores, notes),
        "tests_passed": os.path.exists(tests_marker()),
        "job": JOB.snapshot() if JOB else None,
    }


# --------------------------------------------------------------------- jobs

class Failed(Exception):
    pass


class Stopped(Exception):
    """The Stop button."""


class Job:
    def __init__(self, platform, steps):
        self.platform = platform
        self.steps = [{"name": s, "state": "pending", "note": ""} for s in steps]
        self.lines = []
        self.status = "running"
        self.error = None
        self.lock = threading.Lock()
        self.stop_requested = False
        self.proc = None
        os.makedirs(os.path.join(OUT, "logs"), exist_ok=True)
        stamp = datetime.datetime.now().strftime("%Y-%m-%d_%H%M%S")
        self.log_path = os.path.join(OUT, "logs", "%s_%s.log" % (stamp, platform))
        self._file = open(self.log_path, "a")

    def log(self, line):
        line = "%s  %s" % (datetime.datetime.now().strftime("%H:%M:%S"), line.rstrip())
        with self.lock:
            self.lines.append(line)
            del self.lines[:-600]
            self._file.write(line + "\n")
            self._file.flush()

    def step(self, index, state, note=""):
        with self.lock:
            self.steps[index]["state"] = state
            self.steps[index]["note"] = note

    def snapshot(self):
        with self.lock:
            return {"platform": self.platform, "steps": [dict(s) for s in self.steps],
                    "lines": list(self.lines), "status": self.status, "error": self.error,
                    "log_path": os.path.relpath(self.log_path, ROOT)}

    def run_cmd(self, cmd, shown=None, env=None):
        """Streams a command's output into the log. `shown` hides secrets in the echo."""
        self.log("$ " + (shown or " ".join(cmd)))
        full_env = dict(os.environ)
        # The Xcode "Build Kotlin" phase runs Gradle, which needs a JDK.
        full_env.setdefault("JAVA_HOME", JAVA_HOME)
        full_env.update(env or {})
        self.check_stop()
        # Own process group, so Stop also ends what xcodebuild or Gradle started.
        proc = subprocess.Popen(cmd, cwd=ROOT, env=full_env, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, text=True, bufsize=1, start_new_session=True)
        self.proc = proc
        tail = []
        for line in proc.stdout:
            if line.strip():
                self.log("  " + line)
                tail = (tail + [line.strip()])[-12:]
        code = proc.wait()
        self.proc = None
        self.check_stop()
        if code != 0:
            errors = [l for l in tail if re.search(r"error|failed|FAILURE", l, re.I)]
            raise Failed((errors or tail or ["exit code %d" % proc.returncode])[-1])

    def check_stop(self):
        if self.stop_requested:
            raise Stopped()

    def sleep(self, seconds):
        """Waits, but wakes up for Stop."""
        end = time.time() + seconds
        while time.time() < end:
            self.check_stop()
            time.sleep(1)

    def stop(self):
        self.stop_requested = True
        self.log("■ Stop pressed")
        proc = self.proc
        if proc and proc.poll() is None:
            try:
                os.killpg(proc.pid, 15)
            except ProcessLookupError:
                pass

    def run(self, plan):
        try:
            for index, (name, fn) in enumerate(plan):
                self.check_stop()
                self.step(index, "running")
                self.log("── " + name)
                note = fn(self)
                self.step(index, "skipped" if note and note.startswith("skip") else "done",
                          note or "")
            self.status = "done"
            self.log("✓ Finished")
        except Stopped:
            for s in self.steps:
                if s["state"] == "running":
                    s["state"], s["note"] = "failed", "stopped"
            self.error = "Stopped. Press Release again to carry on: finished steps are skipped."
            self.status = "stopped"
            self.log("■ Stopped")
        except Exception as e:
            msg = str(e) if isinstance(e, (Failed, StoreError)) else repr(e)
            if not isinstance(e, (Failed, StoreError)):
                self.log(traceback.format_exc())
            for s in self.steps:
                if s["state"] == "running":
                    s["state"], s["note"] = "failed", msg
            self.error = msg
            self.status = "failed"
            self.log("✗ " + msg)
        finally:
            self._file.close()


JOB = None
JOB_LOCK = threading.Lock()


def blocking_errors(platform):
    st = state(fresh=True)
    errors = [c for c in st["checks"]
              if c["level"] == "error" and (platform == "all" or c["platform"] in (platform, "both"))]
    return st, errors


def preflight_step(platform):
    def run(job):
        st, errors = blocking_errors(platform)
        for c in errors:
            job.log("✗ %s: %s" % (c["title"], c["detail"]))
        if errors:
            raise Failed("%d check(s) failed: %s" % (len(errors), errors[0]["title"]))
        job.log("All checks passed")
    return run


def tests_marker():
    return os.path.join(OUT, "tests", "passed-%s" % source_fingerprint())


def tests_step(job):
    """Shared logic on every platform, the app's view models, and the widget pictures.
    Skipped when these exact sources passed before (the iOS and Mac releases share it)."""
    marker = tests_marker()
    if os.path.exists(marker):
        return "skip: passed on this exact code"
    job.run_cmd(["./gradlew", ":domain:allTests", ":data:allTests", "--console=plain", "-q"])
    job.run_cmd(["xcodegen", "generate", "--spec", "apple/project.yml", "--project", "apple", "--quiet"])
    for scheme in ("PurrgetsAppTests", "PurrgetsSnapshotTests"):
        job.run_cmd(["xcodebuild", "-quiet", "-project", "apple/Purrgets.xcodeproj", "-scheme", scheme,
                     "-destination", "platform=macOS", "test"])
    os.makedirs(os.path.dirname(marker), exist_ok=True)
    open(marker, "w").close()
    return "all passed"


def tag_step(tag, message):
    def run(job):
        if git("status", "--porcelain", "release-notes"):
            git("add", "release-notes")
            git("commit", "-m", "Update release notes", "--", "release-notes")
            job.log("Committed release notes")
        if git("tag", "--list", tag):
            return "skip: tag %s exists" % tag
        git("tag", "-a", tag, "-m", message)
        job.log("Tagged %s (local only, push with: git push --tags)" % tag)
        return tag
    return run


def plan_for(platform):
    proj = project()
    build_no, version = proj["build"], proj["version"]
    scheme, destination = SCHEMES[platform]
    name = NAMES[platform]
    folder = os.path.join(OUT, platform)
    archive = os.path.join(folder, "Purrgets-%s-%s-%d-%s.xcarchive"
                           % (platform, version, build_no, source_fingerprint()))
    auth = ["-allowProvisioningUpdates",
            "-authenticationKeyPath", os.path.expanduser(ASC_KEY_PATH),
            "-authenticationKeyID", ASC_KEY_ID,
            "-authenticationKeyIssuerID", ASC_ISSUER_ID]
    ids = {}

    def do_archive(job):
        if os.path.exists(os.path.join(archive, "Info.plist")):
            return "skip: archived from this exact code before"
        shutil.rmtree(archive, ignore_errors=True)
        job.run_cmd(["xcodegen", "generate", "--spec", "apple/project.yml", "--project", "apple", "--quiet"])
        job.run_cmd(["xcodebuild", "-quiet", "-project", "apple/Purrgets.xcodeproj",
                     "-scheme", scheme, "-configuration", "Release",
                     "-destination", destination,
                     "-archivePath", archive, "archive"] + auth)
        return "%s (%d)" % (version, build_no)

    def upload(job):
        if asc().find_build(platform, version, build_no):
            return "skip: App Store Connect already has %s (%d)" % (version, build_no)
        options = os.path.join(folder, "ExportOptions.plist")
        with open(options, "wb") as f:
            plistlib.dump({"method": "app-store-connect", "destination": "upload",
                           "teamID": TEAM, "signingStyle": "automatic",
                           "uploadSymbols": True,
                           "manageAppVersionAndBuildNumber": False}, f)
        # No API key here on purpose (same as Waymotion): the Apple ID signed into Xcode can
        # use Apple's cloud-managed distribution certificate, a non-Admin API key can't.
        job.run_cmd(["xcodebuild", "-exportArchive", "-archivePath", archive,
                     "-exportOptionsPlist", options,
                     "-exportPath", os.path.join(folder, "export"),
                     "-allowProvisioningUpdates"])
        return "uploaded"

    def prepare(job):
        ids["version"] = asc().ensure_version(platform, version, log=job.log)
        asc().set_whats_new(ids["version"], load_notes(), log=job.log)
        return version

    def wait(job):
        start, last = time.time(), None
        while time.time() - start < 90 * 60:
            b = asc().find_build(platform, version, build_no)
            now = b["state"] if b else "NOT_SEEN_YET"
            if now != last:
                job.log("Apple processing: %s" % human(now))
                last = now
            if b and b["state"] == "VALID":
                ids["build"] = b["id"]
                return "ready after %d min" % ((time.time() - start) // 60)
            if b and b["state"] in ("INVALID", "FAILED"):
                raise Failed("Apple marked the build %s. The reason is in the email "
                             "App Store Connect sent you." % b["state"].lower())
            job.sleep(30)
        raise Failed("Still processing after 90 min. Press Release %s again later to "
                     "continue from here." % name)

    def attach(job):
        asc().attach_build(ids["version"], ids["build"])
        return "%s (%d)" % (version, build_no)

    return [
        ("checks", "Checks", preflight_step(platform)),
        ("tests", "Tests", tests_step),
        ("archive", "Archive in Xcode", do_archive),
        ("upload", "Upload to App Store Connect", upload),
        ("prepare", "Version %s + What's New" % version, prepare),
        ("wait", "Wait for Apple processing", wait),
        ("attach", "Attach build to %s" % version, attach),
        ("tag", "Tag release", tag_step("%s-%s-%d" % (platform, version, build_no),
                                        "%s %s (%d)" % (name, version, build_no))),
    ]


STEP_ORDER = ["checks", "tests", "archive", "upload", "prepare", "wait", "attach", "tag"]


def plan_all():
    """iPhone and Mac in one go, step by step for both: tests once, both uploads before the
    long wait for Apple, so the two processing times overlap."""
    plans = {p: {key: (name, fn) for key, name, fn in plan_for(p)} for p in SCHEMES}
    out = []
    for key in STEP_ORDER:
        for platform in SCHEMES:
            name, fn = plans[platform][key]
            if key == "tests":
                if platform == "ios":
                    out.append(("Tests", fn))
                continue
            out.append(("%s · %s" % (NAMES[platform], name), fn))
    return out


def start_job(platform, body):
    global JOB
    with JOB_LOCK:
        if JOB and JOB.status == "running":
            raise Failed("A release is still running")
        plan = plan_all() if platform == "all" else [(name, fn) for _, name, fn in plan_for(platform)]
        JOB = Job(platform, [name for name, _ in plan])
    threading.Thread(target=JOB.run, args=(plan,), daemon=True).start()


# ------------------------------------------------------------- other actions

def bump():
    """Build number +1 and version's last part +1 (1.1 -> 1.2), for both apps, committed."""
    if git("status", "--porcelain", PROJECT_YML):
        raise Failed("Commit your changes to apple/project.yml first")
    p = project()
    yml = read(PROJECT_YML)
    yml = yml.replace('MARKETING_VERSION: "%s"' % p["version"], 'MARKETING_VERSION: "%s"' % bump_last(p["version"]), 1)
    yml = yml.replace('CURRENT_PROJECT_VERSION: "%d"' % p["build"], 'CURRENT_PROJECT_VERSION: "%d"' % (p["build"] + 1), 1)
    with open(os.path.join(ROOT, PROJECT_YML), "w") as f:
        f.write(yml)
    p = project()
    msg = "Bump to %s (%d)" % (p["version"], p["build"])
    git("commit", "-m", msg, "--", PROJECT_YML)
    with _cache_lock:
        _cache.clear()
    return msg


def bump_build():
    """Only the build number +1: for a re-upload of the same version."""
    if git("status", "--porcelain", PROJECT_YML):
        raise Failed("Commit your changes to apple/project.yml first")
    p = project()
    yml = read(PROJECT_YML).replace('CURRENT_PROJECT_VERSION: "%d"' % p["build"],
                                    'CURRENT_PROJECT_VERSION: "%d"' % (p["build"] + 1), 1)
    with open(os.path.join(ROOT, PROJECT_YML), "w") as f:
        f.write(yml)
    msg = "Bump build to %d" % (p["build"] + 1)
    git("commit", "-m", msg, "--", PROJECT_YML)
    with _cache_lock:
        _cache.clear()
    return msg


# --------------------------------------------------------------------- http

class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def _send(self, code, body, ctype="application/json"):
        data = body if isinstance(body, bytes) else json.dumps(body).encode()
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(data)

    def _allowed(self):
        # Only this page may drive the tool: blocks DNS rebinding and other sites' fetches.
        port = self.server.server_address[1]
        host_ok = self.headers.get("Host") in ("127.0.0.1:%d" % port, "localhost:%d" % port)
        return host_ok and (self.command == "GET" or self.headers.get("X-Release-Tool") == "1")

    def do_GET(self):
        if not self._allowed():
            return self._send(403, {"error": "forbidden"})
        path, _, query = self.path.partition("?")
        params = dict(p.split("=", 1) for p in query.split("&") if "=" in p)
        try:
            if path == "/":
                with open(os.path.join(HERE, "index.html"), "rb") as f:
                    return self._send(200, f.read(), "text/html; charset=utf-8")
            if path == "/api/state":
                return self._send(200, state(params.get("fresh") == "1"))
            if path == "/api/job":
                return self._send(200, JOB.snapshot() if JOB else None)
            self._send(404, {"error": "not found"})
        except Exception as e:
            self._send(500, {"error": str(e)})

    def do_POST(self):
        if not self._allowed():
            return self._send(403, {"error": "forbidden"})
        length = int(self.headers.get("Content-Length") or 0)
        body = json.loads(self.rfile.read(length) or b"{}")
        try:
            if self.path == "/api/notes":
                save_note(body["lang"], body["text"])
                return self._send(200, {"ok": True})
            if self.path == "/api/bump":
                return self._send(200, {"message": bump()})
            if self.path == "/api/bump-build":
                return self._send(200, {"message": bump_build()})
            if self.path == "/api/stop":
                if JOB and JOB.status == "running":
                    JOB.stop()
                return self._send(200, {"ok": True})
            if self.path in ("/api/release/ios", "/api/release/mac", "/api/release/all"):
                start_job(self.path.rsplit("/", 1)[1], body)
                return self._send(200, {"ok": True})
            self._send(404, {"error": "not found"})
        except (Failed, StoreError) as e:
            self._send(400, {"error": str(e)})
        except Exception as e:
            traceback.print_exc()
            self._send(500, {"error": repr(e)})


def main():
    for port in range(8795, 8815):
        try:
            server = ThreadingHTTPServer(("127.0.0.1", port), Handler)
            break
        except OSError:
            continue
    else:
        sys.exit("No free port between 8795 and 8814")
    url = "http://127.0.0.1:%d" % port
    print("Purrgets release tool: %s  (Ctrl+C to stop)" % url)
    if "--no-browser" not in sys.argv:
        webbrowser.open(url)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print()


if __name__ == "__main__":
    main()
