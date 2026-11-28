import SwiftUI

/// What a card wears for an occasion, behind its content and the cat. Stays in the top few points
/// so it never meets the title, the number or the dots.
struct OccasionDecoration: View {
    var occasion: CardOccasion
    /// Index into `occasion.looks`; anything else falls back to the first.
    var style: Int
    var theme: CardTheme

    var body: some View {
        switch occasion {
        case .christmas:
            if style == 1 { StringLights() } else { SnowCap(onLight: theme.isLight) }
        }
    }
}

/// A string of bulbs sagging across the top edge.
private struct StringLights: View {
    private static let bulbs: [Color] = [Color(hex: 0xC8342B), Color(hex: 0x3F7556), Color(hex: 0xF2B441), Color(hex: 0xF6F1E7)]

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let sag: CGFloat = 7
            func y(_ x: CGFloat) -> CGFloat {
                // Two dips across the card.
                let t = x / w
                return 4 + sag * abs(sin(t * .pi * 2))
            }
            var cord = Path()
            cord.move(to: CGPoint(x: -2, y: y(0)))
            for step in stride(from: 0.0, through: Double(w) + 2, by: 3) {
                cord.addLine(to: CGPoint(x: step, y: y(step)))
            }
            context.stroke(cord, with: .color(Palette.ink), lineWidth: 1.2)
            let count = 9
            for i in 0..<count {
                let x = w * (CGFloat(i) + 0.5) / CGFloat(count)
                let top = y(x)
                let socket = CGRect(x: x - 1.6, y: top, width: 3.2, height: 2.6)
                context.fill(Path(socket), with: .color(Palette.ink))
                let bulb = CGRect(x: x - 2.8, y: top + 2.2, width: 5.6, height: 8)
                context.fill(Path(ellipseIn: bulb), with: .color(Self.bulbs[i % Self.bulbs.count]))
                context.stroke(Path(ellipseIn: bulb), with: .color(Palette.ink.opacity(0.25)), lineWidth: 0.6)
            }
        }
        .frame(height: 22)
        .frame(maxHeight: .infinity, alignment: .top)
        .allowsHitTesting(false)
    }
}

/// Snow lying along the top edge, a few drips hanging down.
private struct SnowCap: View {
    /// On pale cards white snow needs a faint edge to show.
    var onLight: Bool

    var body: some View {
        SnowShape()
            .fill(Color.white)
            .overlay { if onLight { SnowShape().stroke(Palette.ink.opacity(0.12), lineWidth: 1) } }
            .frame(height: 13)
            .frame(maxHeight: .infinity, alignment: .top)
            .allowsHitTesting(false)
    }
}

private struct SnowShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: -2, y: -2))
        path.addLine(to: CGPoint(x: w + 2, y: -2))
        path.addLine(to: CGPoint(x: w + 2, y: h * 0.45))
        // Bumps along the bottom edge, with a couple of longer drips.
        let bumps = 9
        let step = (w + 4) / CGFloat(bumps)
        for i in (0..<bumps).reversed() {
            let x0 = CGFloat(i + 1) * step - 2
            let x1 = CGFloat(i) * step - 2
            let depth: CGFloat = [2, 5].contains(i) ? h : h * 0.62
            path.addQuadCurve(to: CGPoint(x: x1, y: h * 0.45), control: CGPoint(x: (x0 + x1) / 2, y: depth * 1.25))
        }
        path.closeSubpath()
        return path
    }
}

extension CardTheme {
    /// Pale enough that white needs an edge to show on it.
    var isLight: Bool { self == .paper || self == .sand || self == .stone || self == .lemon || self == .peach }
}
