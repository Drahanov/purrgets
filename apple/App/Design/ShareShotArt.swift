#if DEBUG && os(iOS)
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// App Store screenshot for sharing: a phone showing a story with a shared card on it.
/// Same layout as the other shots (headline top-left, phone below, Joe on the phone).
/// DEBUG `--render-share-shot` writes shot-share-6.9.png (1320×2868) to tmp.
enum ShareShotArt {
    @MainActor static func render(store: TrackerStore, to folder: URL) {
        guard let card = card(store) else { return }
        let renderer = ImageRenderer(content: Shot(card: card).frame(width: 660, height: 1434))
        renderer.scale = 2
        guard let image = renderer.cgImage else { return }
        let data = NSMutableData()
        guard let out = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(out, image, nil)
        CGImageDestinationFinalize(out)
        try? (data as Data).write(to: folder.appending(path: "shot-share-6.9.png"))
    }

    /// A trip countdown on its big day. No seasonal dress, so the shot works all year.
    @MainActor private static func card(_ store: TrackerStore) -> WidgetContent? {
        guard let template = store.templates.first(where: { $0.id == "trip" }) else { return nil }
        var draft = EditorDraft(draft: template.draft)
        draft.title = "Holiday trip"
        draft.theme = .sky
        draft.look = .number
        var content = store.content(for: draft, id: "shot-share", size: .small)
        content.value = "100"
        content.unit = "days"
        content.caption = "until 8 Mar"
        content.occasion = nil
        content.cameo = .init(pose: .paws)
        return content
    }

    private struct Shot: View {
        var card: WidgetContent

        var body: some View {
            ZStack(alignment: .topLeading) {
                Color(hex: 0xEE8B3A)
                VStack(alignment: .leading, spacing: 10) {
                    Text("Share your\nbig days")
                        .font(.system(size: 60, weight: .black, design: .rounded))
                        .foregroundStyle(Palette.paper)
                    Text("Post a countdown to your story\nor send it to friends. Joe comes too.")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.paper.opacity(0.9))
                }
                .padding(.leading, 44)
                .padding(.top, 92)
                phone
                    .offset(x: 70, y: 420)
                CatArt(pose: .sitting)
                    .aspectRatio(CatArt.aspect(.sitting), contentMode: .fit)
                    .frame(height: 150)
                    .offset(x: 410, y: 292)
                badge
                    .rotationEffect(.degrees(-5))
                    .offset(x: 300, y: 1290)
            }
            .clipped()
        }

        /// The Home card's big-day button, floating off the phone's edge.
        private var badge: some View {
            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                Text("100 days to go")
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 20, weight: .bold))
                    .padding(.bottom, 3)
            }
            .font(.system(size: 24, weight: .heavy, design: .rounded))
            .foregroundStyle(Palette.paper)
            .padding(.horizontal, 22)
            .padding(.vertical, 13)
            .background(Palette.ink, in: Capsule())
            .shadow(color: .black.opacity(0.3), radius: 16, y: 10)
        }

        private var phone: some View {
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 70, style: .continuous).fill(Color(hex: 0x161514))
                story
                    .clipShape(RoundedRectangle(cornerRadius: 58, style: .continuous))
                    .padding(14)
            }
            .frame(width: 520, height: 1100)
            .shadow(color: .black.opacity(0.3), radius: 30, y: 20)
        }

        /// A story as it looks once posted: the card's colour behind, the card as a sticker.
        private var story: some View {
            let top = card.theme.background
            return ZStack(alignment: .top) {
                LinearGradient(colors: [top, top.mix(with: .black, by: 0.2)], startPoint: .top, endPoint: .bottom)
                VStack(spacing: 0) {
                    statusBar
                    storyHeader
                    HStack(spacing: 10) {
                        Text("can't wait")
                        Image(systemName: "airplane")
                    }
                    .font(.system(size: 30, weight: .heavy))
                    .foregroundStyle(Palette.ink)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .rotationEffect(.degrees(-5))
                    .offset(x: -70)
                    .padding(.top, 150)
                    .zIndex(1)
                    CardShare.Sticker(content: card, size: .small)
                        .environment(\.liveTimers, false)
                        .scaleEffect(1.3)
                        .rotationEffect(.degrees(3))
                        .padding(.top, 60)
                    Spacer()
                    replyBar
                }
            }
        }

    private var statusBar: some View {
            HStack {
                Text("9:41").font(.system(size: 20, weight: .semibold))
                Spacer()
                Image(systemName: "wifi").font(.system(size: 17, weight: .semibold))
                Image(systemName: "battery.100").font(.system(size: 20, weight: .regular))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 38)
            .padding(.top, 26)
            .overlay(alignment: .top) {
                Capsule().fill(Color(hex: 0x161514)).frame(width: 130, height: 38).padding(.top, 16)
            }
        }

        private var storyHeader: some View {
            VStack(spacing: 12) {
                HStack(spacing: 4) {
                    Capsule().fill(.white)
                    Capsule().fill(.white.opacity(0.4))
                    Capsule().fill(.white.opacity(0.4))
                }
                .frame(height: 3)
                HStack(spacing: 10) {
                    Circle()
                        .fill(LinearGradient(colors: [Color(hex: 0xF2B441), Color(hex: 0xEE8B3A)], startPoint: .top, endPoint: .bottom))
                        .overlay {
                            Image(systemName: "person.fill")
                                .font(.system(size: 17))
                                .foregroundStyle(.white)
                        }
                        .frame(width: 36, height: 36)
                    Text("Your story").font(.system(size: 17, weight: .semibold))
                    Text("now").font(.system(size: 17)).opacity(0.7)
                    Spacer()
                    Image(systemName: "ellipsis").font(.system(size: 20, weight: .bold))
                    Image(systemName: "xmark").font(.system(size: 20, weight: .semibold))
                        .padding(.leading, 14)
                }
                .foregroundStyle(.white)
            }
            .padding(.horizontal, 16)
            .padding(.top, 22)
        }

        private var replyBar: some View {
            HStack(spacing: 18) {
                Text("Send message")
                    .font(.system(size: 18))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)
                    .overlay(Capsule().stroke(.white.opacity(0.7), lineWidth: 1.5))
                Image(systemName: "heart").font(.system(size: 26))
                Image(systemName: "paperplane").font(.system(size: 26))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.bottom, 34)
        }
    }
}
#endif
