import SwiftUI

/// Colours and fonts from docs/product/DESIGN.md.
enum Palette {
    static let ink = Color(hex: 0x161514)
    static let tangerine = Color(hex: 0xEE8B3A)
    static let marigold = Color(hex: 0xF2B441)
    static let sand = Color(hex: 0xDDD3B4)
    static let paper = Color(hex: 0xF6F1E7)
    static let nose = Color(hex: 0xF2A0A6)
    static let cream = Color(hex: 0xF6F1E7)
    /// Cat whiskers: outside the body, and drawn over black (concept/cats).
    static let whisker = Color(hex: 0x6B4A45)
    static let whiskerOnInk = Color(hex: 0xCFC8BC)
}

/// Card colours, in colour-wheel order (the swatches show them like this). All light enough that
/// ink text and the black cat stay readable: at least 4.5:1 contrast against ink.
enum CardTheme: CaseIterable {
    case paper, sand, stone, cocoa, clay, tangerine, peach, marigold, lemon, sage, pine, mint, sky, lavender, lilac, blush, coral, cranberry

    var background: Color {
        switch self {
        case .paper: Color(hex: 0xF6F1E7)
        case .sand: Color(hex: 0xDDD3B4)
        case .stone: Color(hex: 0xCBC4B8)
        case .cocoa: Color(hex: 0xB8916F)
        case .clay: Color(hex: 0xDB8A63)
        case .tangerine: Color(hex: 0xEE8B3A)
        case .peach: Color(hex: 0xF7C8A0)
        case .marigold: Color(hex: 0xF2B441)
        case .lemon: Color(hex: 0xF4DC6C)
        case .sage: Color(hex: 0xB7C9A0)
        case .pine: Color(hex: 0x86AE90)
        case .mint: Color(hex: 0xA9D8C3)
        case .sky: Color(hex: 0xA8CBE8)
        case .lavender: Color(hex: 0xC9BBE8)
        case .lilac: Color(hex: 0xD9B3D6)
        case .blush: Color(hex: 0xF4BDB3)
        case .coral: Color(hex: 0xF2907F)
        case .cranberry: Color(hex: 0xD95B4F)
        }
    }
}

extension Font {
    /// SF Pro Rounded. Black for numbers, Heavy for titles, Bold for labels.
    static func rounded(_ size: CGFloat, _ weight: Font.Weight) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

/// Widget sizes we design for.
enum CardSize: String, CaseIterable {
    case small, medium, circular, rectangular, inline

    var isAccessory: Bool { self == .circular || self == .rectangular || self == .inline }

    /// Points on a 6.1" iPhone; used for previews and snapshots.
    var previewSize: CGSize {
        switch self {
        case .small: CGSize(width: 170, height: 170)
        case .medium: CGSize(width: 364, height: 170)
        case .circular: CGSize(width: 76, height: 76)
        case .rectangular: CGSize(width: 172, height: 76)
        case .inline: CGSize(width: 240, height: 22)
        }
    }

    /// Dot limits from the spec: about 100 on Small, 200 on Medium.
    var maxDots: Int32 { self == .medium ? 200 : 100 }
}
