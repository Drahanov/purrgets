import ImageIO
import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import UIKit
#endif

/// A tracker as a picture to send: the card as a sticker (no backdrop), Joe along for the ride,
/// a small "Made with Purrgets" tag under it.
enum CardShare {
    /// The card drawn for sharing as a transparent PNG, at 3× so it stays sharp in chats.
    @MainActor static func png(_ content: WidgetContent, size: CardSize) -> Data? {
        let renderer = ImageRenderer(content: Sticker(content: withJoe(content), size: size))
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
    @MainActor static func file(_ content: WidgetContent, size: CardSize) throws -> URL {
        guard let data = png(content, size: size) else { throw CocoaError(.fileWriteUnknown) }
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

    /// Joe always comes along in a shared picture (unless he's switched off or the card is the long cat).
    private static func withJoe(_ content: WidgetContent) -> WidgetContent {
        var card = content
        if card.cameo == nil, card.style != .longCat, card.catLane || card.style == .number {
            card.cameo = .init(pose: .paws)
        }
        return card
    }

    private struct Sticker: View {
        var content: WidgetContent
        var size: CardSize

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
                MadeWith()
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
    /// The system share sheet with the picture as a file, plus "Instagram Story" when that's possible.
    @MainActor static func present(_ content: WidgetContent, size: CardSize) {
        guard let url = try? file(content, size: size) else { return }
        var extra: [UIActivity] = []
        if InstagramStory.isAvailable { extra.append(InstagramStoryActivity(content: content, size: size)) }
        let sheet = UIActivityViewController(activityItems: [url], applicationActivities: extra)
        // A context menu is still closing when this is tapped; wait for it before presenting.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            topController()?.present(sheet, animated: true)
        }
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
        shareURL.map(UIApplication.shared.canOpenURL) ?? false
    }

    @MainActor static func post(_ content: WidgetContent, size: CardSize) {
        guard let url = shareURL, let sticker = CardShare.png(content, size: size) else { return }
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

/// "Instagram Story" inside the share sheet.
private final class InstagramStoryActivity: UIActivity {
    let content: WidgetContent
    let size: CardSize

    init(content: WidgetContent, size: CardSize) {
        self.content = content
        self.size = size
    }

    override class var activityCategory: UIActivity.Category { .share }
    override var activityType: UIActivity.ActivityType? { .init("com.drahanov.purrgets.instagram-story") }
    override var activityTitle: String? { "Instagram Story" }
    override var activityImage: UIImage? { UIImage(systemName: "camera.circle") }
    override func canPerform(withActivityItems activityItems: [Any]) -> Bool { true }

    override func perform() {
        let content = content, size = size
        Task { @MainActor in
            InstagramStory.post(content, size: size)
        }
        activityDidFinish(true)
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

/// "Instagram Story" right in the menu, so people see it's there. Only when Instagram is installed.
struct InstagramStoryButton: View {
    var content: WidgetContent
    var size: CardSize

    var body: some View {
        #if os(iOS)
        if InstagramStory.isAvailable {
            Button { InstagramStory.post(content, size: size) } label: {
                Label("Instagram Story", systemImage: "camera.circle")
            }
        }
        #endif
    }
}
