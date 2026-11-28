import SwiftUI

/// The card's look for the season on now, picked by seeing it: little previews of None and
/// each look. Shows nothing when no season is on.
struct DecorationPicker: View {
    var model: EditorViewModel

    var body: some View {
        if let occasion = model.occasionNow {
            let selected: Int? = model.draft.decorations ? model.draft.decorationStyle : nil
            HStack(spacing: 12) {
                option(nil, name: "None", selected: selected == nil)
                ForEach(Array(occasion.looks.enumerated()), id: \.offset) { index, name in
                    option(index, name: name, selected: selected == index)
                }
            }
            .sensoryFeedback(.selection, trigger: selected)
        }
    }

    private func option(_ choice: Int?, name: String, selected: Bool) -> some View {
        Button {
            withAnimation(Motion.bouncy) { model.setDecoration(choice) }
        } label: {
            VStack(spacing: 6) {
                LiveCard(content: model.content(decoration: choice), size: .small)
                    .frame(width: 170, height: 170)
                    .scaleEffect(0.4)
                    .frame(width: 68, height: 68)
                    .padding(3)
                    .overlay {
                        if selected {
                            RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(Palette.ink, lineWidth: 2.5)
                        }
                    }
                Text(name)
                    .font(.rounded(12, .heavy))
                    .foregroundStyle(Palette.ink.opacity(selected ? 1 : 0.5))
            }
        }
        .buttonStyle(SquishStyle(scale: 0.92))
        .accessibilityLabel("\(name) decoration")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
