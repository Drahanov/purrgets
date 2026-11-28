#if os(macOS)
import SwiftUI

/// New trackers on the Mac: the same step-by-step flow as the iPhone, in a sheet.
/// Editing an existing tracker keeps MacEditorView.
struct MacCreateView: View {
    @State private var model: EditorViewModel
    private let finish: (Bool) -> Void
    @Environment(\.dismiss) private var dismiss

    init(store: TrackerStore, request: EditorRequest, finish: @escaping (Bool) -> Void) {
        _model = State(initialValue: EditorViewModel(store: store, draft: request.draft, trackerID: request.trackerID))
        self.finish = finish
    }

    var body: some View {
        CreateFlow(model: model, save: { await model.save() }, done: { close(saved: true) })
            .padding(.top, 8)
            .overlay(alignment: .topLeading) {
                Button { close(saved: false) } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .frame(width: 28, height: 28)
                        .background(Palette.ink.opacity(0.07), in: Circle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .padding(14)
                .accessibilityLabel("Close")
            }
            .frame(width: 560, height: 760)
            .background(Palette.paper)
            .tint(Palette.ink)
    }

    private func close(saved: Bool) {
        finish(saved)
        dismiss()
    }
}
#endif
