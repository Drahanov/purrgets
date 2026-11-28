import SwiftUI

/// Joe's one-time tip over the cards: hold a card to share it. Its tail points down at the first card.
struct ShareTip: View {
    var close: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            CatArt(pose: .peek)
                .aspectRatio(CatArt.aspect(.peek), contentMode: .fit)
                .frame(width: 38)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 3) {
                Text(Self.title)
                    .font(.rounded(16, .heavy))
                Text("Pick Joe's pose, then send it or post it to your Instagram Story.")
                    .font(.rounded(13, .bold))
                    .foregroundStyle(Palette.ink.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 26, height: 26)
                    .background(Palette.ink.opacity(0.07), in: Circle())
            }
            .buttonStyle(SquishStyle(scale: 0.85))
            .accessibilityLabel("Close")
        }
        .foregroundStyle(Palette.ink)
        .padding(14)
        .background(alignment: .bottomLeading) {
            ZStack(alignment: .bottomLeading) {
                RoundedRectangle(cornerRadius: 20, style: .continuous).fill(.white)
                // The tail, pointing at the first card below.
                Tail()
                    .fill(.white)
                    .frame(width: 22, height: 11)
                    .offset(x: 34, y: 10)
            }
            .compositingGroup()
            .shadow(color: .black.opacity(0.08), radius: 10, y: 4)
        }
        .padding(.bottom, 10)
        .contentShape(Rectangle())
        .onTapGesture(perform: close)
    }

    private static var title: String {
        #if os(macOS)
        "Right-click a card to share it"
        #else
        "Hold a card to share it"
        #endif
    }

    private struct Tail: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addQuadCurve(to: CGPoint(x: rect.midX - 2, y: rect.maxY), control: CGPoint(x: rect.midX + 2, y: rect.minY + 4))
            path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.minY), control: CGPoint(x: rect.midX - 3, y: rect.minY + 4))
            path.closeSubpath()
            return path
        }
    }
}

/// While the tip is up, the first card shows what "hold" means: a slow press, now and then.
struct HoldDemo: ViewModifier {
    var active: Bool

    func body(content: Content) -> some View {
        if active {
            content.keyframeAnimator(initialValue: 1.0, repeating: true) { view, scale in
                view.scaleEffect(scale)
            } keyframes: { _ in
                CubicKeyframe(1, duration: 1.4)
                CubicKeyframe(0.94, duration: 0.35)
                CubicKeyframe(0.94, duration: 0.5)
                SpringKeyframe(1, duration: 0.5, spring: .bouncy)
            }
        } else {
            content
        }
    }
}

/// On a big day (100 days to go, a year since…) the card gets this button: the day, and share it.
struct BigDayBadge: View {
    var title: String
    var content: WidgetContent
    var size: CardSize

    var body: some View {
        #if os(iOS)
        Button { CardShare.present(content, size: size) } label: { label }
            .buttonStyle(SquishStyle(scale: 0.9))
        #else
        ShareLink(item: CardPicture(content: content, size: size), preview: SharePreview(content.title)) { label }
            .buttonStyle(.plain)
        #endif
    }

    private var label: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
                .symbolEffect(.bounce, options: .repeat(.periodic(delay: 2.5)))
            Text(title)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Image(systemName: "square.and.arrow.up")
                .font(.system(size: 11, weight: .bold))
                .padding(.bottom, 2)
        }
        .font(.rounded(13, .heavy))
        .foregroundStyle(Palette.paper)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Palette.ink, in: Capsule())
        .compositingGroup()
        .shadow(color: .black.opacity(0.18), radius: 6, y: 3)
        .accessibilityLabel("\(title) Share")
    }
}
