import SwiftUI

/// Shown once per occasion per season when the app opens: Joe, dressed for it, says the widgets
/// have dressed up too, and where to switch that off.
struct OccasionAnnouncement: View {
    var occasion: CardOccasion
    var openSettings: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var arrived = false

    var body: some View {
        VStack(spacing: 18) {
            CatArt(pose: .peek)
                .aspectRatio(CatArt.aspect(.peek), contentMode: .fit)
                .frame(width: 130)
                .environment(\.catOutfit, occasion.outfit)
                .offset(y: arrived ? 0 : -40)
                .opacity(arrived ? 1 : 0)
                .padding(.top, 34)
            VStack(spacing: 8) {
                Text(occasion.announcement)
                    .font(.rounded(26, .black))
                    .multilineTextAlignment(.center)
                Text("Your widgets are dressed up for the season. Joe even found a hat.")
                    .font(.rounded(16, .bold))
                    .foregroundStyle(Palette.ink.opacity(0.6))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 24)
            Spacer(minLength: 8)
            VStack(spacing: 6) {
                InkButton(title: "Lovely") { dismiss() }
                Button("Turn it off in Settings") {
                    dismiss()
                    openSettings()
                }
                .font(.rounded(15, .heavy))
                .foregroundStyle(Palette.ink.opacity(0.5))
                .padding(8)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
        .foregroundStyle(Palette.ink)
        .frame(maxWidth: 460)
        .frame(maxWidth: .infinity)
        .background(Palette.paper.ignoresSafeArea())
        .onAppear { withAnimation(.spring(duration: 0.6, bounce: 0.4).delay(0.15)) { arrived = true } }
        #if os(iOS)
        .presentationDetents([.height(430)])
        .presentationCornerRadius(32)
        #else
        .frame(width: 420, height: 440)
        #endif
    }

    /// Once per occasion per season: the season is named by the year it starts in (the holidays run into January).
    static func seenKey(_ occasion: CardOccasion, on date: Date = .now) -> String {
        let parts = Calendar.current.dateComponents([.year, .month], from: date)
        let season = (parts.month ?? 1) >= 7 ? (parts.year ?? 0) : (parts.year ?? 0) - 1
        return "seenOccasion-\(occasion)-\(season)"
    }
}

extension CardOccasion {
    /// Joe's line when it starts.
    var announcement: String {
        switch self {
        case .christmas: "The holidays have started"
        }
    }
}
