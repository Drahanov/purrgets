#if DEBUG
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// App Store In-App Event pictures, drawn from real cards: Joe in his Santa hat over snowy
/// Christmas widgets on Cranberry. No words, as Apple asks. DEBUG `--render-event` writes
/// event-card.png (1920×1080) and event-details.png (1080×1920) to tmp.
enum EventArt {
    @MainActor static func render(store: TrackerStore, to folder: URL) {
        let cards = Self.cards(store)
        write(Scene(cards: cards, wide: true).frame(width: 960, height: 540), to: folder.appending(path: "event-card.png"))
        write(Scene(cards: cards, wide: false).frame(width: 540, height: 960), to: folder.appending(path: "event-details.png"))
        // App Store screenshot, 6.9" (1320×2868); the 6.5" size is cut from it.
        write(ChristmasShot(cards: shotCards(store)).frame(width: 660, height: 1434), to: folder.appending(path: "shot-christmas-6.9.png"))
        // Mac App Store screenshot, 1440×900.
        write(MacChristmasShot(cards: shotCards(store) + cards).frame(width: 720, height: 450), to: folder.appending(path: "shot-christmas-mac.png"))
    }

    /// The Home Screen in the screenshot: four Christmas-y widgets, two sizes.
    @MainActor private static func shotCards(_ store: TrackerStore) -> [Card] {
        func card(_ id: String, _ size: CardSize, look: Int, pose: WidgetContent.Cameo.Pose?, theme: CardTheme) -> Card? {
            guard let template = store.templates.first(where: { $0.id == id }) else { return nil }
            var draft = EditorDraft(draft: template.draft)
            draft.theme = theme
            var content = store.content(for: draft, id: "shot-\(id)", size: size)
            content.occasion = .christmas
            content.decorationStyle = look
            content.cameo = pose.map { .init(pose: $0) }
            return Card(content: content, size: size)
        }
        return [
            card("christmas", .medium, look: 0, pose: .hang, theme: .paper),
            card("new-year", .small, look: 1, pose: .tall, theme: .tangerine),
            card("winter", .small, look: 0, pose: nil, theme: .marigold),
            card("new-years-eve", .medium, look: 1, pose: nil, theme: .sand),
        ].compactMap { $0 }
    }

    @MainActor private static func write(_ view: some View, to url: URL) {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.cgImage else { return }
        let data = NSMutableData()
        guard let out = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(out, image, nil)
        CGImageDestinationFinalize(out)
        try? (data as Data).write(to: url)
    }

    struct Card { var content: WidgetContent; var size: CardSize }

    @MainActor private static func cards(_ store: TrackerStore) -> [Card] {
        func card(_ id: String, _ size: CardSize, look: Int, pose: WidgetContent.Cameo.Pose?, theme: CardTheme? = nil) -> Card? {
            guard let template = store.templates.first(where: { $0.id == id }) else { return nil }
            var draft = EditorDraft(draft: template.draft)
            if let theme { draft.theme = theme }
            var content = store.content(for: draft, id: "event-\(id)", size: size)
            content.occasion = .christmas
            content.decorationStyle = look
            content.cameo = pose.map { .init(pose: $0) }
            return Card(content: content, size: size)
        }
        return [
            card("christmas", .small, look: 0, pose: .paws, theme: .paper),
            card("new-years-eve", .medium, look: 1, pose: nil, theme: .marigold),
            card("winter", .small, look: 1, pose: .tall, theme: .tangerine),
        ].compactMap { $0 }
    }

    private struct Scene: View {
        var cards: [Card]
        var wide: Bool

        var body: some View {
            ZStack {
                // Warm cranberry with a glow behind the widgets, like a lit window.
                Color(hex: 0xB43A31)
                RadialGradient(colors: [Color(hex: 0xE2665A), Color(hex: 0xB43A31).opacity(0)],
                               center: wide ? UnitPoint(x: 0.62, y: 0.45) : UnitPoint(x: 0.5, y: 0.5),
                               startRadius: 10, endRadius: wide ? 520 : 560)
                Snowfall()
                if wide { landscape } else { portrait }
                Garland()
                    .frame(height: wide ? 70 : 80)
                    .frame(maxHeight: .infinity, alignment: .top)
                Snowbank()
                    .fill(.white)
                    .frame(height: wide ? 70 : 90)
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
            .clipped()
            .environment(\.catOutfit, .santaHat)
        }

        /// Joe big on the left, sitting in his hat; the widgets piled up to his right.
        private var landscape: some View {
            HStack(alignment: .bottom, spacing: 0) {
                joe(height: 330)
                    .padding(.leading, 70)
                    .padding(.bottom, 38)
                ZStack {
                    tile(cards[1], scale: 0.9).rotationEffect(.degrees(3)).offset(x: 20, y: -105)
                    tile(cards[0], scale: 1.15).rotationEffect(.degrees(-7)).offset(x: -135, y: 70)
                    tile(cards[2], scale: 1.1).rotationEffect(.degrees(6)).offset(x: 110, y: 80)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }

        /// Widgets stacked down the page, Joe sitting at the bottom on the snow.
        private var portrait: some View {
            ZStack {
                tile(cards[1], scale: 1.2).rotationEffect(.degrees(-3)).offset(y: -270)
                tile(cards[0], scale: 1.2).rotationEffect(.degrees(-6)).offset(x: -125, y: -30)
                tile(cards[2], scale: 1.2).rotationEffect(.degrees(6)).offset(x: 125, y: -5)
                joe(height: 300)
                    .offset(x: -20, y: 290)
            }
        }

        private func joe(height: CGFloat) -> some View {
            CatArt(pose: .sitting)
                .aspectRatio(CatArt.aspect(.sitting), contentMode: .fit)
                .frame(height: height)
                .shadow(color: .black.opacity(0.25), radius: 14, y: 8)
        }

        private func tile(_ card: Card, scale: CGFloat) -> some View {
            let frame = card.size.previewSize
            return TrackerCardPreview(content: card.content, size: card.size)
                .environment(\.liveTimers, false)
                .scaleEffect(scale)
                .frame(width: frame.width * scale, height: frame.height * scale)
                .compositingGroup()
                .shadow(color: .black.opacity(0.3), radius: 20, y: 14)
        }
    }

    /// Fairy lights strung across the top in two loose loops.
    private struct Garland: View {
        private static let bulbs: [Color] = [Color(hex: 0xF2B441), Color(hex: 0x3F7556), Color(hex: 0xF6F1E7), Color(hex: 0x2E2B45)]

        var body: some View {
            Canvas { context, size in
                let w = size.width
                func y(_ x: CGFloat) -> CGFloat { 6 + (size.height - 26) * abs(sin(x / w * .pi * 2)) }
                var cord = Path()
                cord.move(to: CGPoint(x: -4, y: y(0)))
                for x in stride(from: 0.0, through: Double(w) + 4, by: 4) { cord.addLine(to: CGPoint(x: x, y: y(x))) }
                context.stroke(cord, with: .color(Color(hex: 0x161514)), lineWidth: 2.5)
                let count = 22
                for i in 0..<count {
                    let x = w * (CGFloat(i) + 0.5) / CGFloat(count)
                    let top = y(x)
                    let color = Self.bulbs[i % Self.bulbs.count]
                    // A soft glow, the socket, the bulb.
                    context.fill(Path(ellipseIn: CGRect(x: x - 14, y: top - 2, width: 28, height: 32)), with: .color(color.opacity(0.28)))
                    context.fill(Path(CGRect(x: x - 3.5, y: top, width: 7, height: 6)), with: .color(Color(hex: 0x161514)))
                    context.fill(Path(ellipseIn: CGRect(x: x - 6, y: top + 5, width: 12, height: 17)), with: .color(color))
                }
            }
        }
    }

    /// A soft drift of snow along the bottom.
    private struct Snowbank: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.45))
            path.addCurve(to: CGPoint(x: rect.width * 0.45, y: rect.minY + rect.height * 0.35),
                          control1: CGPoint(x: rect.width * 0.15, y: rect.minY - rect.height * 0.1),
                          control2: CGPoint(x: rect.width * 0.3, y: rect.minY + rect.height * 0.6))
            path.addCurve(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.3),
                          control1: CGPoint(x: rect.width * 0.62, y: rect.minY + rect.height * 0.05),
                          control2: CGPoint(x: rect.width * 0.85, y: rect.minY + rect.height * 0.55))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.closeSubpath()
            return path
        }
    }

    /// The App Store screenshot: same layout as the others (headline top-left, phone below,
    /// Joe sitting on the phone), dressed for Christmas.
    private struct ChristmasShot: View {
        var cards: [Card]

        var body: some View {
            ZStack(alignment: .topLeading) {
                Color(hex: 0xB43A31)
                RadialGradient(colors: [Color(hex: 0xD9594C), Color(hex: 0xB43A31).opacity(0)],
                               center: UnitPoint(x: 0.5, y: 0.62), startRadius: 10, endRadius: 620)
                Snowfall()
                VStack(alignment: .leading, spacing: 10) {
                    Text("Count down\nto Christmas")
                        .font(.system(size: 60, weight: .black, design: .rounded))
                        .lineSpacing(-4)
                        .foregroundStyle(Palette.paper)
                    Text("Snowy widgets, and Joe\nfound a Santa hat.")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.paper.opacity(0.85))
                }
                .padding(.leading, 44)
                .padding(.top, 92)
                phone
                    .offset(x: 80, y: 410)
                CatArt(pose: .sitting)
                    .aspectRatio(CatArt.aspect(.sitting), contentMode: .fit)
                    .frame(height: 150)
                    .environment(\.catOutfit, .santaHat)
                    .offset(x: 420, y: 280)
            }
            .clipped()
        }

        private var phone: some View {
            let width: CGFloat = 520
            return ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 70, style: .continuous).fill(Color(hex: 0x161514))
                RoundedRectangle(cornerRadius: 58, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0xF3E6D8), Color(hex: 0xE9D5C4)], startPoint: .top, endPoint: .bottom))
                    .padding(14)
                VStack(spacing: 0) {
                    HStack {
                        Text("9:41").font(.system(size: 20, weight: .semibold))
                        Spacer()
                        Image(systemName: "wifi").font(.system(size: 17, weight: .semibold))
                        Image(systemName: "battery.100").font(.system(size: 20, weight: .regular))
                    }
                    .foregroundStyle(Palette.ink)
                    .padding(.horizontal, 52)
                    .padding(.top, 40)
                    .overlay(alignment: .top) {
                        Capsule().fill(Color(hex: 0x161514)).frame(width: 130, height: 38).padding(.top, 30)
                    }
                    VStack(spacing: 22) {
                        widget(cards[0])
                        HStack(spacing: 24) {
                            widget(cards[1])
                            widget(cards[2])
                        }
                        widget(cards[3])
                    }
                    .padding(.top, 40)
                    Spacer()
                }
            }
            .frame(width: width, height: 1100)
            .shadow(color: .black.opacity(0.3), radius: 30, y: 20)
        }

        private func widget(_ card: Card) -> some View {
            let frame = card.size.previewSize
            let scale: CGFloat = 1.08
            return VStack(spacing: 6) {
                TrackerCardPreview(content: card.content, size: card.size)
                    .environment(\.liveTimers, false)
                    .scaleEffect(scale)
                    .frame(width: frame.width * scale, height: frame.height * scale)
                    .compositingGroup()
                    .shadow(color: .black.opacity(0.08), radius: 6, y: 3)
                Text("Purrgets").font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.ink.opacity(0.7))
            }
        }
    }

    /// The Mac screenshot: text on the left, snowy widgets floating on the right, like the other Mac shots.
    private struct MacChristmasShot: View {
        /// shotCards (4) then the event cards (3).
        var cards: [Card]

        var body: some View {
            ZStack(alignment: .topLeading) {
                Color(hex: 0xB43A31)
                RadialGradient(colors: [Color(hex: 0xD9594C), Color(hex: 0xB43A31).opacity(0)],
                               center: UnitPoint(x: 0.68, y: 0.5), startRadius: 10, endRadius: 420)
                Snowfall()
                Garland().frame(height: 46)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Count down\nto Christmas")
                        .font(.system(size: 40, weight: .black, design: .rounded))
                        .foregroundStyle(Palette.paper)
                    Text("Snowy widgets on your desktop,\nand Joe found a Santa hat.")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.paper.opacity(0.85))
                }
                .padding(.leading, 40)
                .padding(.top, 110)
                ZStack {
                    tile(cards[3], scale: 0.5).rotationEffect(.degrees(-3)).offset(x: -10, y: -100)
                    tile(cards[0], scale: 0.5).rotationEffect(.degrees(3)).offset(x: 45, y: 5)
                    tile(cards[1], scale: 0.62).rotationEffect(.degrees(-6)).offset(x: -95, y: 100)
                    tile(cards[2], scale: 0.62).rotationEffect(.degrees(5)).offset(x: 110, y: 112)
                }
                .frame(width: 360, height: 400)
                .position(x: 525, y: 225)
                CatArt(pose: .sitting)
                    .aspectRatio(CatArt.aspect(.sitting), contentMode: .fit)
                    .frame(height: 105)
                    .environment(\.catOutfit, .santaHat)
                    .position(x: 150, y: 370)
                Snowbank()
                    .fill(.white)
                    .frame(height: 50)
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
            .clipped()
        }

        private func tile(_ card: Card, scale: CGFloat) -> some View {
            let frame = card.size.previewSize
            return TrackerCardPreview(content: card.content, size: card.size)
                .environment(\.liveTimers, false)
                .scaleEffect(scale)
                .frame(width: frame.width * scale, height: frame.height * scale)
                .compositingGroup()
                .shadow(color: .black.opacity(0.28), radius: 14, y: 10)
        }
    }

    /// Soft snow dots scattered over the background, the same every time.
    private struct Snowfall: View {
        var body: some View {
            Canvas { context, size in
                for i in 0..<140 {
                    let x = (sin(Double(i) * 12.9898) * 43758.5453).truncatingRemainder(dividingBy: 1)
                    let y = (sin(Double(i) * 78.233) * 12345.6789).truncatingRemainder(dividingBy: 1)
                    let r = 1.5 + abs((sin(Double(i) * 3.3) * 999).truncatingRemainder(dividingBy: 1)) * 3.5
                    let point = CGPoint(x: abs(x) * size.width, y: abs(y) * size.height)
                    context.fill(Path(ellipseIn: CGRect(x: point.x - r, y: point.y - r, width: r * 2, height: r * 2)),
                                 with: .color(.white.opacity(0.35)))
                }
            }
        }
    }
}
#endif
