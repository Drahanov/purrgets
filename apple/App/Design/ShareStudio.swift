#if os(iOS)
import SwiftUI

/// "Share image": the picture as it will be sent, Joe's pose and the Purrgets tag to tap,
/// then Instagram Story or the usual share sheet.
struct ShareStudio: View {
    var content: WidgetContent
    var size: CardSize

    @Environment(\.dismiss) private var dismiss
    @AppStorage("share.credit") private var credit = true
    @State private var pose: WidgetContent.Cameo.Pose?
    @State private var started = false
    @State private var natural = CGSize.zero
    @Namespace private var ring

    private var options: CardShare.Options { .init(pose: pose, credit: credit) }
    private var poses: [WidgetContent.Cameo.Pose] { CardShare.poses(for: content.style) }

    var body: some View {
        VStack(spacing: 18) {
            header
            preview
            if !poses.isEmpty { poseRow }
            creditChip
            buttons
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .background(Palette.paper.ignoresSafeArea())
        .foregroundStyle(Palette.ink)
        .onAppear {
            guard !started else { return }
            started = true
            pose = CardShare.defaultOptions(for: content).pose
        }
    }

    private var header: some View {
        ZStack {
            Text("Share")
                .font(.rounded(17, .heavy))
            HStack {
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .frame(width: 32, height: 32)
                        .background(Palette.ink.opacity(0.07), in: Circle())
                }
                .buttonStyle(SquishStyle(scale: 0.88))
                .accessibilityLabel("Close")
            }
        }
    }

    /// The real picture, shrunk to fit whatever room is left.
    private var preview: some View {
        GeometryReader { geo in
            let scale = natural.width > 0 ? min(1.25, geo.size.width / natural.width, geo.size.height / natural.height) : 1
            CardShare.Sticker(content: CardShare.card(content, pose: pose), size: size, credit: credit)
                .environment(\.liveTimers, false)
                .fixedSize()
                .onGeometryChange(for: CGSize.self) { $0.size } action: { natural = $0 }
                .scaleEffect(scale)
                .frame(width: geo.size.width, height: geo.size.height)
                .animation(Motion.snappy, value: credit)
        }
        .frame(maxHeight: .infinity)
    }

    private var poseRow: some View {
        VStack(spacing: 8) {
            Text("Joe")
                .font(.rounded(13, .heavy))
                .foregroundStyle(Palette.ink.opacity(0.45))
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(poses, id: \.self) { option in
                        thumbnail(option)
                    }
                    thumbnail(nil)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 4)
            }
            .scrollIndicators(.hidden)
            .padding(.horizontal, -20)
            // Soft edges, so a cut-off card reads as "more this way".
            .mask {
                HStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: 16)
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 32)
                }
                .padding(.horizontal, -20)
            }
        }
    }

    private func thumbnail(_ option: WidgetContent.Cameo.Pose?) -> some View {
        let frame = size.previewSize
        let scale = 64 / frame.height
        let picked = option == pose
        return Button {
            withAnimation(Motion.bouncy) { pose = option }
        } label: {
            VStack(spacing: 6) {
                TrackerCardPreview(content: CardShare.card(content, pose: option), size: size)
                    .environment(\.liveTimers, false)
                    .scaleEffect(scale)
                    .frame(width: frame.width * scale, height: frame.height * scale)
                    .padding(3)
                    .overlay {
                        if picked {
                            RoundedRectangle(cornerRadius: 22 * scale + 3, style: .continuous)
                                .stroke(Palette.ink, lineWidth: 2.5)
                                .matchedGeometryEffect(id: "ring", in: ring)
                        }
                    }
                Text(option?.shareName ?? "No Joe")
                    .font(.rounded(12, .heavy))
                    .foregroundStyle(Palette.ink.opacity(picked ? 1 : 0.5))
            }
        }
        .buttonStyle(SquishStyle(scale: 0.92))
        .sensoryFeedback(.selection, trigger: pose)
    }

    private var creditChip: some View {
        Chip(selected: credit) {
            withAnimation(Motion.snappy) { credit.toggle() }
        } label: {
            Label("Made with Purrgets", systemImage: credit ? "checkmark" : "plus")
        }
    }

    private var buttons: some View {
        HStack(spacing: 10) {
            if InstagramStory.isAvailable {
                Button {
                    InstagramStory.post(content, size: size, options: options)
                    dismiss()
                } label: {
                    Label("Instagram Story", systemImage: "camera")
                        .font(.rounded(16, .heavy))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(Palette.ink.opacity(0.08), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(SquishStyle())
            }
            InkButton(title: "Share", systemImage: "square.and.arrow.up") {
                CardShare.shareSheet(content, size: size, options: options) { dismiss() }
            }
        }
    }
}

private extension WidgetContent.Cameo.Pose {
    var shareName: String {
        switch self {
        case .paws: "Peeking"
        case .tail: "Tail"
        case .hang: "Hanging"
        case .walk: "Walking"
        case .tall: "Standing"
        }
    }
}
#endif
