import ImageIO
import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import UIKit
#endif

/// A tracker as a picture to send: the card as a sticker (no backdrop), Joe along for the ride,
/// a small "Made with Purrgets" tag under it.
enum CardShare {
    /// What the person picked on the share screen.
    struct Options: Equatable {
        /// Joe's pose on the picture; nil leaves him out.
        var pose: WidgetContent.Cameo.Pose?
        /// The small "Made with Purrgets" tag under the card.
        var credit = true
    }

    /// Joe's poses that suit this card: Dots only gets the narrow ones that keep off the dots,
    /// the long cat none (it already is Joe).
    static func poses(for style: WidgetContent.Style) -> [WidgetContent.Cameo.Pose] {
        switch style {
        case .longCat: []
        case .dots: [.hang, .tail, .tall]
        default: [.paws, .tail, .hang, .walk, .tall]
        }
    }

    /// The pose a share starts on: the one on the card now if it fits, otherwise the first that does.
    static func defaultOptions(for content: WidgetContent) -> Options {
        let poses = poses(for: content.style)
        let current = content.cameo?.pose
        return Options(pose: poses.contains { $0 == current } ? current : poses.first)
    }

    /// The card with the picked Joe on it.
    static func card(_ content: WidgetContent, pose: WidgetContent.Cameo.Pose?) -> WidgetContent {
        var card = content
        card.cameo = pose.map { .init(pose: $0) }
        // Dots make room for Joe only while he's there.
        if case .dots = card.style { card.catLane = pose != nil }
        return card
    }

    /// The card drawn for sharing as a transparent PNG, at 3× so it stays sharp in chats.
    @MainActor static func png(_ content: WidgetContent, size: CardSize, options: Options? = nil) -> Data? {
        let options = options ?? defaultOptions(for: content)
        let renderer = ImageRenderer(content: Sticker(content: card(content, pose: options.pose), size: size, credit: options.credit))
        renderer.scale = 3
        renderer.isOpaque = false
        guard let cgImage = renderer.cgImage else { return nil }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, cgImage, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }

    /// The picture as a real file: chat apps like Telegram only take files or images, not loose data.
    @MainActor static func file(_ content: WidgetContent, size: CardSize, options: Options? = nil) throws -> URL {
        guard let data = png(content, size: size, options: options) else { throw CocoaError(.fileWriteUnknown) }
        let folder = FileManager.default.temporaryDirectory.appending(path: "Share", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "\(fileName(content.title)).png")
        try data.write(to: url, options: .atomic)
        return url
    }

    private static func fileName(_ title: String) -> String {
        let cleaned = title.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>")).joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "Purrgets" : String(cleaned.prefix(60))
    }

    /// The picture itself; the share screen shows this same view as its preview.
    struct Sticker: View {
        var content: WidgetContent
        var size: CardSize
        var credit = true

        var body: some View {
            let frame = size.previewSize
            let scale: CGFloat = size == .medium ? 1.2 : 1.6
            VStack(spacing: 14) {
                TrackerCardPreview(content: content, size: size)
                    .environment(\.liveTimers, false)
                    .scaleEffect(scale)
                    .frame(width: frame.width * scale, height: frame.height * scale)
                    // One layer first, or the shadow lands behind every word on the card.
                    .compositingGroup()
                    .shadow(color: .black.opacity(0.18), radius: 14, y: 8)
                if credit { MadeWith() }
            }
            // Room for the shadow; everything around the card stays see-through.
            .padding(.horizontal, 26)
            .padding(.top, 18)
            .padding(.bottom, 22)
        }
    }

    /// A small white tag, so it reads on light and dark chats and stories alike.
    private struct MadeWith: View {
        var body: some View {
            HStack(spacing: 6) {
                Image("ShareIcon")
                    .resizable()
                    .frame(width: 18, height: 18)
                    .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                Text("Made with Purrgets")
                    .font(.rounded(11, .heavy))
                    .foregroundStyle(Palette.ink.opacity(0.7))
            }
            .padding(.leading, 4)
            .padding(.trailing, 9)
            .padding(.vertical, 4)
            .background(.white, in: Capsule())
            .compositingGroup()
            .shadow(color: .black.opacity(0.12), radius: 4, y: 2)
        }
    }
}

#if os(iOS)
extension CardShare {
    /// The share screen: pick Joe and the tag, then Instagram Story or the system share sheet.
    @MainActor static func present(_ content: WidgetContent, size: CardSize) {
        let studio = UIHostingController(rootView: ShareStudio(content: content, size: size))
        studio.view.backgroundColor = UIColor(Palette.paper)
        studio.sheetPresentationController?.prefersGrabberVisible = true
        // A context menu is still closing when this is tapped; wait for it before presenting.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            topController()?.present(studio, animated: true)
        }
    }

    /// The system share sheet with the picture as a file. `done` runs when something was sent.
    @MainActor static func shareSheet(_ content: WidgetContent, size: CardSize, options: Options, done: @escaping () -> Void) {
        guard let url = try? file(content, size: size, options: options) else { return }
        let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        sheet.completionWithItemsHandler = { _, completed, _, _ in
            if completed { done() }
        }
        topController()?.present(sheet, animated: true)
    }

    @MainActor static func topController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        var controller = scene?.keyWindow?.rootViewController
        while let presented = controller?.presentedViewController, !presented.isBeingDismissed {
            controller = presented
        }
        return controller
    }
}

/// Instagram's "share to Story": the card goes on the pasteboard as a sticker over the card's own colour.
/// Instagram asks for a Meta app id (`MetaAppID` in Info.plist); without one the button stays hidden.
enum InstagramStory {
    private static var appID: String? {
        let id = Bundle.main.object(forInfoDictionaryKey: "MetaAppID") as? String
        return id?.isEmpty == false ? id : nil
    }

    private static var shareURL: URL? {
        appID.flatMap { URL(string: "instagram-stories://share?source_application=\($0)") }
    }

    @MainActor static var isAvailable: Bool {
        #if DEBUG
        // Screenshots on the simulator, which has no Instagram.
        if ProcessInfo.processInfo.arguments.contains("--fake-instagram") { return true }
        #endif
        return shareURL.map(UIApplication.shared.canOpenURL) ?? false
    }

    @MainActor static func post(_ content: WidgetContent, size: CardSize, options: CardShare.Options) {
        guard let url = shareURL, let sticker = CardShare.png(content, size: size, options: options) else { return }
        let top = UIColor(content.theme.background)
        let item: [String: Any] = [
            "com.instagram.sharedSticker.stickerImage": sticker,
            "com.instagram.sharedSticker.backgroundTopColor": top.hex,
            "com.instagram.sharedSticker.backgroundBottomColor": top.darker(0.18).hex,
        ]
        UIPasteboard.general.setItems([item], options: [.expirationDate: Date().addingTimeInterval(5 * 60)])
        UIApplication.shared.open(url)
    }
}

private extension UIColor {
    var hex: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        func byte(_ v: CGFloat) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(r), byte(g), byte(b))
    }

    func darker(_ amount: CGFloat) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return UIColor(red: r * (1 - amount), green: g * (1 - amount), blue: b * (1 - amount), alpha: 1)
    }
}
#endif

/// The picture as a file, made only when it's actually shared (menus get built far more often than used).
struct CardPicture: Transferable {
    var content: WidgetContent
    var size: CardSize

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .png) { picture in
            SentTransferredFile(try await CardShare.file(picture.content, size: picture.size))
        }
    }
}

/// "Share image" for a menu or toolbar.
struct ShareCardButton: View {
    var content: WidgetContent
    var size: CardSize

    var body: some View {
        #if os(iOS)
        Button { CardShare.present(content, size: size) } label: {
            Label("Share image", systemImage: "square.and.arrow.up")
        }
        #else
        ShareLink(item: CardPicture(content: content, size: size), preview: SharePreview(content.title)) {
            Label("Share image", systemImage: "square.and.arrow.up")
        }
        #endif
    }
}
