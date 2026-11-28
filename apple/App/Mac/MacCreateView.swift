#if os(macOS)
import SwiftUI

/// New trackers on the Mac: the step-by-step flow in a panel that slides in from the window's
/// right edge, full height, like an inspector. The trackers stay visible behind it.
/// Editing an existing tracker keeps MacEditorView.
struct MacCreatePanel: View {
    @State private var model: EditorViewModel
    /// Called once, with true when the tracker was saved.
    private let finish: (Bool) -> Void

    init(store: TrackerStore, request: EditorRequest, finish: @escaping (Bool) -> Void) {
        _model = State(initialValue: EditorViewModel(store: store, draft: request.draft, trackerID: request.trackerID))
        self.finish = finish
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("New \(model.draft.kind.name.lowercased())")
                    .font(.rounded(15, .heavy))
                Spacer()
                Button { finish(false) } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 26, height: 26)
                        .background(Palette.ink.opacity(0.07), in: Circle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel("Close")
            }
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 6)
            CreateFlow(model: model, save: { await model.save() }, done: { finish(true) })
        }
        .frame(width: 440)
        .frame(maxHeight: .infinity)
        // The shadow belongs to the panel's background only: on the whole view it fell behind
        // every word and button inside (the grey smudge under the title).
        .background {
            Rectangle()
                .fill(Palette.paper)
                .shadow(color: .black.opacity(0.18), radius: 24, x: -6)
                .ignoresSafeArea()
        }
        .overlay(alignment: .leading) {
            Rectangle().fill(Palette.ink.opacity(0.1)).frame(width: 1).ignoresSafeArea()
        }
        .tint(Palette.ink)
    }
}
#endif
