import SwiftUI

/// Explains cameos (a cat drops by the card now and then) and lets the user turn them off.
/// A mini card of this tracker in its own style plays through the poses, so the user sees what they get.
struct CatVisitsSection: View {
    var model: EditorViewModel

    /// The long cat card already is a cat, so Joe stays out of it.
    private var isLongCat: Bool { model.draft.look == .longCat }

    var body: some View {
        if isLongCat {
            longCatNote
        } else {
            visits
        }
    }

    /// On the long cat style Joe isn't a visitor: he is the progress. No toggle, just what it means.
    private var longCatNote: some View {
        EditorSection(title: "Joe") {
            HStack(alignment: .center, spacing: 14) {
                LiveCard(content: model.content(look: .longCat), size: .small)
                    .frame(width: 170, height: 170)
                    .scaleEffect(0.6)
                    .frame(width: 102, height: 102)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Joe is the progress").font(.rounded(17, .black))
                    Text("He stretches a little more every day. When his nose reaches the edge, you’ve made it.")
                        .font(.rounded(13, .bold))
                        .foregroundStyle(Palette.ink.opacity(0.55))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .foregroundStyle(Palette.ink)
    }

    private var visits: some View {
        EditorSection(title: "Visitor") {
            HStack(alignment: .center, spacing: 14) {
                CameoReel(content: model.content(look: model.draft.look), on: model.draft.cameos)
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.draft.cameos ? "Mr Joe Long" : "Mr Joe Long is out")
                        .font(.rounded(17, .black))
                        .contentTransition(.opacity)
                    Text("We don't like him. He bothers us. But we let him swing by your widget now and then: hanging off the top, strolling past, waving his tail. Poke him if you must.")
                        .font(.rounded(13, .bold))
                        .foregroundStyle(Palette.ink.opacity(0.55))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Toggle(isOn: cameos) {
                Text("Let him swing by").font(.rounded(15, .heavy))
            }
            .toggleStyle(.switch)
        }
        .foregroundStyle(Palette.ink)
        .motion(Motion.snappy, value: model.draft.cameos)
        .sensoryFeedback(.selection, trigger: model.draft.cameos)
    }

    private var cameos: Binding<Bool> {
        Binding(get: { model.draft.cameos }, set: { model.draft.cameos = $0 })
    }
}

/// A small card whose cat changes pose every couple of seconds (the widget does it every 5 minutes).
struct CameoReel: View {
    var content: WidgetContent
    var on: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let poses = WidgetContent.Cameo.Pose.allCases
    private static let step = 2.2

    var body: some View {
        TimelineView(.periodic(from: .now, by: Self.step)) { context in
            LiveCard(content: card(at: context.date), size: .small)
                .frame(width: 170, height: 170)
                .scaleEffect(0.6)
                .frame(width: 102, height: 102)
        }
        .accessibilityHidden(true)
    }

    private func card(at date: Date) -> WidgetContent {
        var card = content
        card.cameo = on ? cameo(at: date) : nil
        return card
    }

    private func cameo(at date: Date) -> WidgetContent.Cameo {
        guard !reduceMotion else { return .init(pose: .paws) }
        let tick = Int(date.timeIntervalSinceReferenceDate / Self.step)
        return .init(
            pose: Self.poses[tick % Self.poses.count],
            look: [0, -1, 1][tick % 3]
        )
    }
}
