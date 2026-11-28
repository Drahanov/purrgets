import SwiftUI

/// Making a new tracker, one question per screen. Every step has the same shape and nothing scrolls:
/// the widget as it will look, one question, one short line, one answer, Next.
/// Only the basics are asked; finer settings (dot size, exact time) wait in Edit.
struct CreateFlow: View {
    @Bindable var model: EditorViewModel
    /// Saves the tracker; true when it worked.
    var save: () async -> Bool
    /// Closes the editor after the celebration.
    var done: () -> Void

    @State private var step: Step = .name
    @State private var forward = true
    @State private var nameShakes = 0
    @FocusState private var nameFocused: Bool
    /// "See it as" on the last step; nil shows the size that suits the style.
    @State private var seeAs: CardSize?
    /// Short screens (small iPhones, a low Mac window): a smaller card and question.
    @State private var compact = false
    /// The steps' content goes on below the visible part.
    @State private var more = false
    /// After Save: the card takes the stage, paws burst out, Joe lands, then the editor closes.
    @State private var celebrating = false
    /// 0 nothing yet · 1 the card arrives · 2 Joe arrives · 3 everything settles.
    @State private var beat = 0
    @Namespace private var cardSpace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    #if DEBUG
    private static var usedLaunchArguments = false
    #endif

    enum Step: Int, CaseIterable {
        case name, when, look, colour, joe
    }

    var body: some View {
        ZStack {
            if celebrating {
                celebration.transition(.opacity)
            } else {
                steps.transition(.opacity)
            }
        }
        .background(Palette.paper.ignoresSafeArea())
        .sensoryFeedback(.success, trigger: celebrating)
    }

    private var steps: some View {
        VStack(spacing: 0) {
            StepBar(count: Step.allCases.count, current: step.rawValue)
                .padding(.horizontal, 24)
                .padding(.top, 4)

            // Card, question and answer scroll when the screen (or the Mac window) is too short;
            // Back / Next stay pinned at the bottom.
            ScrollView {
            VStack(spacing: 0) {
            hero
                .matchedGeometryEffect(id: "card", in: cardSpace)
                .frame(height: compact ? 160 : 210)
                .padding(.top, compact ? 8 : 14)

            VStack(spacing: 8) {
                Text(question)
                    .font(.rounded(compact ? 24 : 28, .black))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(hint)
                    .font(.rounded(16, .bold))
                    .foregroundStyle(Palette.ink.opacity(0.55))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
            }
            .padding(.horizontal, 24)
            .padding(.top, 18)
            .id("q\(step.rawValue)")
            .transition(slide)

            answer
                .padding(.horizontal, 24)
                .padding(.top, compact ? 16 : 22)
                .padding(.bottom, 16)
                .id("a\(step.rawValue)")
                .transition(slide)
            }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .onScrollGeometryChange(for: Bool.self, of: { $0.contentSize.height - $0.contentOffset.y - $0.containerSize.height > 4 }) { _, more in self.more = more }
            // When more is below, the last line fades out instead of being cut by the buttons.
            .overlay(alignment: .bottom) {
                LinearGradient(colors: [Palette.paper.opacity(0), Palette.paper], startPoint: .top, endPoint: .bottom)
                    .frame(height: 36)
                    .opacity(more ? 1 : 0)
                    .allowsHitTesting(false)
                    .animation(.easeOut(duration: 0.2), value: more)
            }

            buttons
                .padding(.top, 8)
        }
        .onGeometryChange(for: Bool.self, of: { $0.size.height < 720 }) { compact = $0 }
        .foregroundStyle(Palette.ink)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
        .background(Palette.paper.ignoresSafeArea())
        .motion(Motion.gentle, value: model.draft.look)
        #if DEBUG
        .task {
            // Screenshots: `--create-step 2` opens on that step (0-based). Only the first flow after
            // launch: every later + must start fresh, or a closed draft seems to come back.
            guard !Self.usedLaunchArguments else { return }
            Self.usedLaunchArguments = true
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "--create-step"), i + 1 < args.count,
               let n = Int(args[i + 1]), let target = Step(rawValue: n) {
                if model.draft.isTitleEmpty { model.draft.title = "Christmas" }
                step = target
            }
            if let i = args.firstIndex(of: "--create-look"), i + 1 < args.count,
               let look = EditorDraft.Look(rawValue: args[i + 1]) {
                pick(look)
            }
            // `--create-save`: saves after a moment, to film the celebration.
            if args.contains("--create-save") {
                try? await Task.sleep(for: .seconds(1.5))
                finish()
            }
        }
        #endif
    }

    private var slide: AnyTransition {
        .asymmetric(
            insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
            removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)
        )
    }

    // MARK: Hero: the widget itself

    /// On the look step the card is the answer: swipe it (or tap the arrows) to change the style.
    @ViewBuilder private var hero: some View {
        if step == .look {
            #if os(iOS)
            TabView(selection: look) {
                ForEach(model.draft.looks) { option in
                    card(for: option)
                        .tag(option)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            #else
            // The Mac has no swipe pages: the style chips below change the card.
            card(for: model.draft.look)
            #endif
        } else if step == .joe {
            // Joe tries his poses on the real card, a couple of seconds each (the widget: every 5 minutes).
            TimelineView(.periodic(from: .now, by: 2.2)) { context in
                card(for: model.draft.look, at: context.date)
            }
        } else {
            card(for: model.draft.look)
        }
    }

    private func card(for look: EditorDraft.Look, at date: Date? = nil) -> some View {
        let size = (step == .colour || step == .joe ? seeAs : nil) ?? Self.size(for: look)
        let frame = size.previewSize
        let shrink: CGFloat = compact ? 0.74 : 1
        var content = model.content(look: look, size: size)
        if let date, content.cameo != nil {
            let tick = Int(date.timeIntervalSinceReferenceDate / 2.2)
            let poses = WidgetContent.Cameo.Pose.allCases
            content.cameo = .init(pose: poses[tick % poses.count], look: [0, -1, 1][tick % 3])
        }
        return Group {
            if size.isAccessory {
                // Lock Screen widgets are drawn in white, so they sit on a dark wallpaper here.
                LiveCard(content: content, size: size)
                    .frame(width: frame.width, height: frame.height)
                    .scaleEffect(1.5 * shrink)
                    .frame(width: 300 * shrink, height: 150 * shrink)
                    .background(Color(white: 0.14), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            } else {
                LiveCard(content: content, size: size)
                    .frame(width: frame.width, height: frame.height)
                    .scaleEffect(shrink)
                    .frame(width: frame.width * shrink, height: frame.height * shrink)
                    .shadow(color: Palette.ink.opacity(0.12), radius: 14, y: 8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .transition(.scale(scale: 0.9).combined(with: .opacity))
        .id(size)
    }

    private static func size(for look: EditorDraft.Look) -> CardSize {
        (look == .bar || look == .longCat) ? .medium : .small
    }

    private var look: Binding<EditorDraft.Look> {
        Binding(get: { model.draft.look }, set: { pick($0) })
    }

    private func pick(_ look: EditorDraft.Look) {
        model.setLook(look)
        // A countdown reads best with the days left dark, so they run out as the day comes.
        if look == .dots { model.draft.fillPast = model.draft.kind != .countdown }
    }

    // MARK: Words

    private var question: String {
        switch (step, model.draft.kind) {
        case (.name, .countdown): "What are you waiting for?"
        case (.name, .timeSince): "What are you counting?"
        case (.name, .progress): "What are you tracking?"
        case (.when, .countdown): "When is it?"
        case (.when, .timeSince): "When did it start?"
        case (.when, .progress): "What should fill up?"
        case (.look, _): "Pick a look"
        case (.colour, _): "Pick a colour"
        case (.joe, _): "Meet Mr Joe Long"
        }
    }

    private var hint: String {
        switch (step, model.draft.kind) {
        case (.name, _): "This shows on your widget."
        case (.when, .progress): "The widget fills up as it goes by."
        case (.when, _): "Slide the ruler, tap the date or pick one below."
        case (.look, _): model.draft.look.hint(model.draft.kind)
        case (.colour, _): "You can change all of this later."
        case (.joe, _):
            model.draft.look == .longCat
                ? "On this look he is the progress: he grows a little longer every day."
                : "We don't like him. He bothers us. But we let him swing by your widget now and then. Poke him if you must."
        }
    }

    // MARK: Answers

    @ViewBuilder private var answer: some View {
        switch step {
        case .name: nameAnswer
        case .when: whenAnswer
        case .look: lookAnswer
        case .colour: colourAnswer
        case .joe: joeAnswer
        }
    }

    private var nameAnswer: some View {
        VStack(spacing: 14) {
            TextField("Name", text: $model.draft.title,
                      prompt: Text("Type a name").foregroundStyle(Palette.ink.opacity(0.3)))
                .font(.rounded(22, .heavy))
                .multilineTextAlignment(.center)
                .textFieldStyle(.plain)
                .focused($nameFocused)
                .submitLabel(.next)
                .onSubmit(next)
                .padding(.vertical, 16)
                .padding(.horizontal, 16)
                .background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(model.titleMissing ? Palette.tangerine : Palette.ink.opacity(nameFocused ? 0.45 : 0.15),
                                lineWidth: model.titleMissing ? 2.5 : 1.5)
                }
                .shake(nameShakes)
            // One tap instead of typing.
            Hints("Or tap one") {
                ForEach(model.draft.kind.nameIdeas, id: \.self) { idea in
                    Chip(selected: model.draft.title == idea, action: { model.draft.title = idea }) {
                        Text(idea)
                    }
                }
            }
        }
        .motion(Motion.snappy, value: model.titleMissing)
        .task {
            guard model.draft.isTitleEmpty else { return }
            try? await Task.sleep(for: .milliseconds(450))
            nameFocused = true
        }
    }

    @ViewBuilder private var whenAnswer: some View {
        switch model.draft.kind {
        case .countdown, .timeSince:
            VStack(spacing: 16) {
                DateControls(draft: $model.draft, showsTime: false)
                    .padding(18)
                    .background(.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                Hints("Quick picks") {
                    ForEach(DateIdea.ideas(for: model.draft.kind), id: \.name) { idea in
                        let date = idea.date()
                        Chip(selected: Calendar.current.isDate(model.draft.day, inSameDayAs: date), action: {
                            withAnimation(Motion.gentle) { model.draft.day = date }
                        }) { Text(idea.name) }
                    }
                    if model.draft.kind == .countdown { timeHint }
                }
            }
        case .progress:
            RangeControls(draft: $model.draft, invalid: model.rangeInvalid)
        }
    }

    /// The exact time, offered as one more hint: "+ Add a time", then the time itself.
    @ViewBuilder private var timeHint: some View {
        if let time = model.draft.time {
            HStack(spacing: 6) {
                DatePicker("Time", selection: Binding(get: { time }, set: { model.draft.time = $0 }), displayedComponents: .hourAndMinute)
                    .labelsHidden()
                Button {
                    withAnimation(Motion.snappy) { model.draft.time = nil; model.draft.zoneID = nil }
                } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Palette.ink.opacity(0.4))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove time")
            }
        } else {
            Chip(selected: false, action: {
                withAnimation(Motion.snappy) {
                    model.draft.time = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: model.draft.day)
                }
            }) { Label("Add a time", systemImage: "plus") }
        }
    }

    /// The card above can be swiped; the hints below are the same choices as taps.
    private var lookAnswer: some View {
        VStack(spacing: 14) {
            Hints(nil) {
                ForEach(model.draft.looks) { option in
                    Chip(selected: model.draft.look == option, action: { withAnimation(Motion.gentle) { pick(option) } }) {
                        Text(option.name)
                    }
                }
            }
            if model.draft.look == .dots {
                Hints("Dots") {
                    ForEach(WidgetContent.Dots.Shape.allCases, id: \.self) { shape in
                        Chip(selected: model.draft.dotShape == shape, action: { model.draft.dotShape = shape }) {
                            Text(shape.label)
                        }
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
                Hints("One dot is") {
                    ForEach(EditorDraft.DotUnit.allCases) { unit in
                        Chip(selected: model.draft.dotUnit == unit, action: { model.draft.dotUnit = unit }) {
                            Text(unit.label)
                        }
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
                Hints("Dark dots show") {
                    ForEach([false, true], id: \.self) { past in
                        Chip(selected: model.draft.fillPast == past, action: { model.draft.fillPast = past }) {
                            Text(past ? "Time gone" : "Time left")
                        }
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .sensoryFeedback(.selection, trigger: model.draft.look)
    }

    private var colourAnswer: some View {
        VStack(spacing: 22) {
            ThemeSwatches(theme: $model.draft.theme)
            Hints("See it as") {
                ForEach([CardSize.small, .medium, .rectangular], id: \.self) { size in
                    let current = seeAs ?? Self.size(for: model.draft.look)
                    Chip(selected: current == size, action: { withAnimation(Motion.gentle) { seeAs = size } }) {
                        Text(size.label)
                    }
                }
            }
        }
    }

    /// The long cat card already is Joe, so there's nothing to switch.
    @ViewBuilder private var joeAnswer: some View {
        if model.draft.look != .longCat {
            Toggle(isOn: $model.draft.cameos) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.draft.cameos ? "Let him swing by" : "Mr Joe Long is out")
                        .font(.rounded(17, .black))
                        .contentTransition(.opacity)
                    Text("Hanging off the top, strolling past, waving his tail.")
                        .font(.rounded(13, .bold))
                        .foregroundStyle(Palette.ink.opacity(0.55))
                }
            }
            .toggleStyle(.switch)
            .padding(16)
            .background(.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .sensoryFeedback(.selection, trigger: model.draft.cameos)
        }
    }

    // MARK: Back / Next

    private var buttons: some View {
        let last = step == Step.allCases.last
        return HStack(spacing: 10) {
            if step != .name {
                Button { go(-1) } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .bold))
                        .frame(width: 56, height: 56)
                        .background(.white, in: Circle())
                        .overlay { Circle().stroke(Palette.ink.opacity(0.12), lineWidth: 1.5) }
                }
                .buttonStyle(SquishStyle(scale: 0.9))
                .accessibilityLabel("Back")
                .transition(.scale.combined(with: .opacity))
            }
            InkButton(title: last ? "Save" : "Next", systemImage: model.phase == .saved ? "checkmark" : nil) {
                if last { finish() } else { next() }
            }
            .disabled(model.phase != .editing)
        }
        .motion(Motion.snappy, value: step)
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }

    // MARK: Save: the unboxing

    private func finish() {
        nameFocused = false
        Task {
            guard await save() else {
                if model.titleMissing { forward = false; withAnimation(Motion.gentle) { step = .name } }
                return
            }
            withAnimation(.smooth(duration: 0.4)) { celebrating = true }
            if reduceMotion {
                beat = 3
                try? await Task.sleep(for: .milliseconds(1200))
                done()
                return
            }
            for (delay, next) in [(350, 1), (650, 2), (900, 3)] {
                try? await Task.sleep(for: .milliseconds(delay))
                withAnimation(.spring(duration: 0.6, bounce: 0.35)) { beat = next }
            }
            try? await Task.sleep(for: .milliseconds(1300))
            done()
        }
    }

    @ViewBuilder private var celebration: some View {
        let size = seeAs.flatMap { $0.isAccessory ? nil : $0 } ?? Self.size(for: model.draft.look)
        // The card as it will be, Joe only once he has arrived (and only if he's allowed).
        let content: WidgetContent = {
            var card = model.content(look: model.draft.look, size: size)
            if beat < 2 { card.cameo = nil }
            return card
        }()
        HomeScreenArrival(content: content, size: size, beat: beat)
    }

    private func next() {
        switch step {
        case .name:
            guard model.checkTitle() else {
                nameShakes += 1
                nameFocused = true
                return
            }
            nameFocused = false
        case .when:
            if model.draft.kind == .progress, model.draft.period == .custom, model.draft.rangeEnd < model.draft.rangeStart { return }
        case .look, .colour, .joe:
            break
        }
        go(1)
    }

    private func go(_ delta: Int) {
        guard let target = Step(rawValue: step.rawValue + delta) else { return }
        forward = delta > 0
        withAnimation(Motion.gentle) { step = target }
    }
}

/// How far along you are: one segment per step, filled up to the current one.
private struct StepBar: View {
    var count: Int
    var current: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { index in
                Capsule()
                    .fill(Palette.ink.opacity(index <= current ? 1 : 0.12))
                    .frame(height: 5)
            }
        }
        .motion(Motion.snappy, value: current)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(current + 1) of \(count)")
    }
}

private extension EditorDraft.Kind {
    /// Tap-to-fill names on the first step.
    var nameIdeas: [String] {
        switch self {
        case .countdown: ["Holiday", "Birthday", "Trip", "Christmas", "New Year", "Wedding", "Concert", "Payday"]
        case .timeSince: ["No sugar", "No smoking", "Gym", "Together", "New job", "Sober"]
        case .progress: ["This year", "This month", "This week", "Project", "Goal"]
        }
    }
}

private extension EditorDraft.Look {
    func hint(_ kind: EditorDraft.Kind) -> String {
        switch self {
        case .number: "Just the number, big and clear."
        case .ring:
            kind == .timeSince
                ? "A ring that fills up to your next milestone, like 100 days."
                : "A ring that fills up as time goes by."
        case .dots:
            switch kind {
            case .countdown: "One dot for each day left."
            case .timeSince: "One dot for each day, up to your next milestone."
            case .progress: "One dot for each day."
            }
        case .bar: "A bar that fills up as time goes by."
        case .longCat: "Joe grows longer every day."
        }
    }
}

/// A row of tap-to-pick choices with a small label, wrapping onto more lines when needed.
private struct Hints<Content: View>: View {
    var title: String?
    @ViewBuilder var content: Content

    init(_ title: String?, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 8) {
            if let title {
                Text(title)
                    .font(.rounded(13, .heavy))
                    .foregroundStyle(Palette.ink.opacity(0.45))
            }
            // One line, never a half-hidden second one: centred when it fits, otherwise it slides
            // sideways with soft edges so it reads as "more this way".
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { content }
                ScrollView(.horizontal) {
                    HStack(spacing: 8) { content }
                        .padding(.horizontal, 24)
                }
                .scrollIndicators(.hidden)
                .padding(.horizontal, -24)
                .mask {
                    HStack(spacing: 0) {
                        LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: 24)
                        Color.black
                        LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 36)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// Lays chips out in centred lines, starting a new line when one is full.
private struct WrapLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let lines = lines(for: subviews, width: width)
        let height = lines.map(\.height).reduce(0, +) + spacing * CGFloat(max(lines.count - 1, 0))
        return CGSize(width: proposal.width ?? lines.map(\.width).max() ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in lines(for: subviews, width: bounds.width) {
            var x = bounds.midX - line.width / 2
            for index in line.items {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (line.height - size.height) / 2), proposal: .unspecified)
                x += size.width + spacing
            }
            y += line.height + spacing
        }
    }

    private struct Line { var items: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func lines(for subviews: Subviews, width: CGFloat) -> [Line] {
        var lines: [Line] = []
        var line = Line()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let added = line.items.isEmpty ? size.width : line.width + spacing + size.width
            if added > width, !line.items.isEmpty {
                lines.append(line)
                line = Line()
            }
            line.width = line.items.isEmpty ? size.width : line.width + spacing + size.width
            line.height = max(line.height, size.height)
            line.items.append(index)
        }
        if !line.items.isEmpty { lines.append(line) }
        return lines
    }
}

/// Quick picks for the date step.
private struct DateIdea {
    var name: String
    var date: () -> Date

    static func ideas(for kind: EditorDraft.Kind) -> [DateIdea] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        func add(_ unit: Calendar.Component, _ value: Int) -> () -> Date {
            { calendar.date(byAdding: unit, value: value, to: today) ?? today }
        }
        /// The next time this day comes round (today counts).
        func next(month: Int, day: Int) -> () -> Date {
            { calendar.nextDate(after: today.addingTimeInterval(-1), matching: DateComponents(month: month, day: day), matchingPolicy: .nextTime) ?? today }
        }
        switch kind {
        case .countdown:
            return [
                DateIdea(name: "Tomorrow", date: add(.day, 1)),
                DateIdea(name: "In a week", date: add(.day, 7)),
                DateIdea(name: "In a month", date: add(.month, 1)),
                DateIdea(name: "Christmas", date: next(month: 12, day: 25)),
                DateIdea(name: "New Year", date: next(month: 1, day: 1)),
            ]
        case .timeSince, .progress:
            return [
                DateIdea(name: "Today", date: { today }),
                DateIdea(name: "Yesterday", date: add(.day, -1)),
                DateIdea(name: "A week ago", date: add(.day, -7)),
                DateIdea(name: "A month ago", date: add(.month, -1)),
                DateIdea(name: "A year ago", date: add(.year, -1)),
            ]
        }
    }
}

private extension WidgetContent.Dots.Shape {
    var label: String {
        switch self {
        case .circle: "Circles"
        case .square: "Squares"
        case .paw: "Paws"
        }
    }
}

private extension EditorDraft.DotUnit {
    /// Reads on from "One dot is".
    var label: String {
        switch self {
        case .auto: "Best fit"
        case .day: "A day"
        case .week: "A week"
        case .month: "A month"
        }
    }
}

// MARK: - After Save

/// After Save: a little Home Screen in edit mode. Icons wiggle and make room, the widget drops into its
/// spot, Joe lands on it, the wiggling stops. It shows exactly what happens next.
private struct HomeScreenArrival: View {
    var content: WidgetContent
    var size: CardSize
    var beat: Int

    private static let screen = CGSize(width: 300, height: 600)
    @State private var fit: CGFloat = 1
    private static let columns = 4
    private static let icon: CGFloat = 54
    private static let side: CGFloat = 24
    private static let top: CGFloat = 70
    private static let rowGap: CGFloat = 26
    private static var columnGap: CGFloat { (screen.width - side * 2 - icon * CGFloat(columns)) / CGFloat(columns - 1) }
    private static let rows = 6

    /// Cells the widget takes: 2×2 for Small, 4×2 for Medium.
    private var taken: Set<Int> {
        guard beat >= 1 else { return [] }
        return size == .medium ? [0, 1, 2, 3, 4, 5, 6, 7] : [0, 1, 4, 5]
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            wallpaper
            TimelineView(.animation(paused: beat >= 3)) { context in
                let time = context.date.timeIntervalSinceReferenceDate
                ZStack(alignment: .topLeading) {
                    ForEach(0..<Self.apps.count, id: \.self) { index in
                        let cell = cellFor(app: index)
                        appIcon(index)
                            .rotationEffect(.degrees(beat >= 3 ? 0 : sin(time * 20 + Double(index) * 1.7) * 2.2))
                            .position(position(of: cell))
                            .opacity(cell < Self.columns * Self.rows ? 1 : 0)
                    }
                    widget
                        .rotationEffect(.degrees(beat >= 3 || beat < 1 ? 0 : sin(time * 20) * 1.2))
                }
            }
            dock
        }
        .frame(width: Self.screen.width, height: Self.screen.height)
        .clipShape(RoundedRectangle(cornerRadius: 48, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 48, style: .continuous).stroke(Palette.ink, lineWidth: 8)
        }
        .scaleEffect(beat == 0 ? 1.08 : 1)
        // Fits short screens and low Mac windows: the phone shrinks rather than gets cut off.
        .scaleEffect(fit)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: CGFloat.self, of: { min(1, ($0.size.height - 40) / Self.screen.height, ($0.size.width - 40) / Self.screen.width) }) { fit = max($0, 0.5) }
    }

    /// Icons fill the free cells in order, so taking cells pushes them along (and the last ones off).
    private func cellFor(app index: Int) -> Int {
        var free = -1
        var cell = 0
        while true {
            if !taken.contains(cell) { free += 1 }
            if free == index { return cell }
            cell += 1
        }
    }

    private func position(of cell: Int) -> CGPoint {
        let column = CGFloat(cell % Self.columns)
        let row = CGFloat(cell / Self.columns)
        return CGPoint(
            x: Self.side + column * (Self.icon + Self.columnGap) + Self.icon / 2,
            y: Self.top + row * (Self.icon + Self.rowGap) + Self.icon / 2
        )
    }

    private var widget: some View {
        let width = size == .medium ? Self.screen.width - Self.side * 2 : Self.icon * 2 + Self.columnGap
        let height = Self.icon * 2 + Self.rowGap - 4
        let frame = size.previewSize
        let scale = min(width / frame.width, height / frame.height)
        return LiveCard(content: content, size: size)
            .frame(width: frame.width, height: frame.height)
            .scaleEffect(scale)
            .frame(width: frame.width * scale, height: frame.height * scale)
            .shadow(color: .black.opacity(0.25), radius: 10, y: 6)
            .position(x: Self.side + width / 2, y: Self.top + height / 2 - 2)
            .offset(y: beat >= 1 ? 0 : -Self.screen.height * 0.6)
            .scaleEffect(beat >= 1 ? 1 : 1.3)
    }

    private var wallpaper: some View {
        LinearGradient(colors: [Color(hex: 0x2E2B45), Color(hex: 0x7A5A7E), Color(hex: 0xE59A6B)], startPoint: .top, endPoint: .bottom)
    }

    private var dock: some View {
        HStack(spacing: Self.columnGap) {
            ForEach(Self.dockApps.indices, id: \.self) { index in
                iconTile(Self.dockApps[index])
            }
        }
        .padding(12)
        .background(.white.opacity(0.22), in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        .frame(maxWidth: .infinity)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .padding(.horizontal, 12)
        .padding(.bottom, 14)
    }

    private func appIcon(_ index: Int) -> some View {
        iconTile(Self.apps[index])
    }

    private func iconTile(_ app: (String, UInt32)) -> some View {
        RoundedRectangle(cornerRadius: 13, style: .continuous)
            .fill(Color(hex: app.1))
            .frame(width: Self.icon, height: Self.icon)
            .overlay {
                Image(systemName: app.0)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(.white)
            }
    }

    private static let apps: [(String, UInt32)] = [
        ("message.fill", 0x4CC764), ("camera.fill", 0x8E8E93), ("map.fill", 0x5AA9E6), ("music.note", 0xF2545B),
        ("calendar", 0xF26B5B), ("clock.fill", 0x2B2B2E), ("gearshape.fill", 0x9A9AA0), ("photo.fill", 0xF2B441),
        ("envelope.fill", 0x3D8BFD), ("cloud.sun.fill", 0x4BA3E3), ("book.fill", 0xEE8B3A), ("heart.fill", 0xF25C7A),
        ("cart.fill", 0x5BC0A8), ("gamecontroller.fill", 0x7A6FF0), ("note.text", 0xF2C94C), ("figure.walk", 0x4CC764),
    ]
    private static let dockApps: [(String, UInt32)] = [
        ("phone.fill", 0x4CC764), ("safari.fill", 0x3D8BFD), ("message.fill", 0x4CC764), ("music.note", 0xF2545B),
    ]
}
