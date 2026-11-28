import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// A tracker as a picture to send: the card on paper, Joe along for the ride, a small credit line.
enum CardShare {
    /// The card drawn for sharing as PNG, at 3× so it stays sharp in chats.
    @MainActor static func png(_ content: WidgetContent, size: CardSize) -> Data? {
        let renderer = ImageRenderer(content: Poster(content: withJoe(content), size: size))
        renderer.scale = 3
        guard let cgImage = renderer.cgImage else { return nil }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, cgImage, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }

    /// Joe always comes along in a shared picture (unless he's switched off or the card is the long cat).
    private static func withJoe(_ content: WidgetContent) -> WidgetContent {
        var card = content
        if card.cameo == nil, card.style != .longCat, card.catLane || card.style == .number {
            card.cameo = .init(pose: .paws)
        }
        return card
    }

    private struct Poster: View {
        var content: WidgetContent
        var size: CardSize

        var body: some View {
            let frame = size.previewSize
            let scale: CGFloat = size == .medium ? 1.2 : 1.6
            VStack(spacing: 22) {
                TrackerCardPreview(content: content, size: size)
                    .environment(\.liveTimers, false)
                    .scaleEffect(scale)
                    .frame(width: frame.width * scale, height: frame.height * scale)
                    // One layer first, or the shadow lands behind every word on the card.
                    .compositingGroup()
                    .shadow(color: Palette.ink.opacity(0.15), radius: 18, y: 10)
                HStack(spacing: 8) {
                    CatArt(pose: .peek)
                        .aspectRatio(CatArt.aspect(.peek), contentMode: .fit)
                        .frame(height: 18)
                    Text("Made with Purrgets")
                        .font(.rounded(15, .heavy))
                        .foregroundStyle(Palette.ink.opacity(0.55))
                }
            }
            .padding(44)
            .frame(minWidth: 420, minHeight: 420)
            .background(Palette.paper)
        }
    }
}

/// The picture, made only when it's actually shared (menus get built far more often than used).
struct CardPicture: Transferable {
    var content: WidgetContent
    var size: CardSize

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { picture in
            guard let data = await CardShare.png(picture.content, size: picture.size) else {
                throw CocoaError(.fileWriteUnknown)
            }
            return data
        }
        .suggestedFileName { "\($0.content.title).png" }
    }
}

/// "Share image" for a menu or toolbar.
struct ShareCardButton: View {
    var content: WidgetContent
    var size: CardSize

    var body: some View {
        ShareLink(item: CardPicture(content: content, size: size), preview: SharePreview(content.title)) {
            Label("Share image", systemImage: "square.and.arrow.up")
        }
    }
}
