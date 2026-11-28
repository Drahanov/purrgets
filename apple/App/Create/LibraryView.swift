import SharedLogic
import SwiftUI

/// Ready-made trackers. Tap one to open it in the editor, prefilled.
struct LibraryView: View {
    var pick: (EditorDraft) -> Void
    @Environment(TrackerStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    ForEach(store.templateSections, id: \.section) { group in
                        VStack(alignment: .leading, spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(group.section.title).font(.rounded(22, .black))
                                Text(group.section.subtitle)
                                    .font(.rounded(14, .bold))
                                    .foregroundStyle(Palette.ink.opacity(0.55))
                            }
                            TemplateGrid(templates: group.templates, pick: pick)
                        }
                    }
                }
                .padding(18)
            }
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle("Library")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Close")
                }
            }
        }
        .tint(Palette.ink)
        .frame(minWidth: Platform.isMac ? 560 : nil, minHeight: Platform.isMac ? 560 : nil)
    }
}

/// One library section's cards.
struct TemplateGrid: View {
    var templates: [Template]
    var spacing: CGFloat? = nil
    var minCell: CGFloat? = nil
    var pick: (EditorDraft) -> Void
    @Environment(TrackerStore.self) private var store

    var body: some View {
        grid {
            ForEach(Array(templates.enumerated()), id: \.element.id) { index, template in
                let draft = EditorDraft(draft: template.draft)
                let small = store.content(for: draft, id: template.id, size: .small)
                let size = small.homeSize
                Button { pick(draft) } label: {
                    LiveCard(content: size == .small ? small : store.content(for: draft, id: template.id, size: size),
                             size: size, index: index)
                }
                .buttonStyle(SquishStyle(scale: 0.96))
                .hoverLift()
                .cardSpan(size)
                .arrive(index)
            }
        }
    }

    private func grid(@ViewBuilder _ content: () -> some View) -> some View {
        CardGrid(spacing: spacing ?? 14, minCell: minCell ?? 150) { content() }
    }
}

extension TemplateSection {
    var title: String {
        switch self {
        case .holidays: "Holidays"
        case .seasons: "Seasons"
        case .life: "Big days"
        case .habits: "Days since"
        case .progress: "Progress"
        default: ""
        }
    }

    var subtitle: String {
        switch self {
        case .holidays: "Count down to the next one."
        case .seasons: "Until the weather turns."
        case .life: "Change the date to yours."
        case .habits: "Count every day you keep it up."
        case .progress: "Watch the time fill up."
        default: ""
        }
    }
}
