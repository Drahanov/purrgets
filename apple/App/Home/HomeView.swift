import SharedLogic
import SwiftUI
import WidgetKit

/// What the editor opens with. [sourceID] names the card or button it zooms out of.
struct EditorRequest: Identifiable {
    let id = UUID().uuidString
    var draft: EditorDraft
    var trackerID: String?
    var sourceID: String
}

enum HomeSheet: String, Identifiable {
    case library, calendar, cats, settings, occasion
    var id: Self { self }
}

/// A just-saved tracker the "Add to Home Screen" guide shows.
struct GuideRequest: Identifiable {
    let id: String
}

/// The grid of tracker cards. Each card is drawn like its widget, live.
struct HomeView: View {
    @Environment(TrackerStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("hideWidgetGuide") private var hideGuide = false
    /// The pull-the-cat intro has been seen (or skipped). Existing users never get it.
    @AppStorage("seenIntro") private var seenIntro = false
    /// Joe's "hold a card to share it" tip has been shown (it's shown once).
    @AppStorage("seenShareTip") private var seenShareTip = false
    @State private var shareTip = false
    /// Big-day badges already tapped ("trackerID|2026-11-29"): each goes away once used.
    @AppStorage("usedBigDays") private var usedBigDays = ""
    #if DEBUG
    @State private var debugBigDay = false
    #endif

    @State private var editor: EditorRequest?
    @State private var sheet: HomeSheet?
    @State private var guide: GuideRequest?
    /// Opened once the sheet or editor on screen has gone (SwiftUI shows one at a time).
    @State private var nextEditor: EditorRequest?
    /// Mac: a new tracker is made in a panel that slides in from the window's right edge.
    @State private var createPanel: EditorRequest?
    /// A sheet to open once the current one has gone (the announcement's "Turn it off in Settings").
    @State private var nextSheet: HomeSheet?
    @State private var nextGuide: GuideRequest?
    @State private var menuOpen = false
    @State private var deleting: Tracker?
    #if os(macOS)
    @State private var router = MacRouter.shared
    #endif
    @Namespace private var zoom

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            #if os(macOS)
            MacHome(
                section: $router.section,
                showsContent: store.isLoaded && !showsIntro,
                trackers: { card($0, index: $1) },
                empty: { emptyShelf },
                create: create,
                pickDraft: { open($0, from: CreateMenu.sourceID) }
            )
            #else
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HomeHeader(count: store.trackers.count) { sheet = .cats }
                    if store.isLoaded, !showsIntro {
                        if store.trackers.isEmpty {
                            emptyShelf
                        } else {
                            if shareTip {
                                ShareTip { withAnimation(Motion.snappy) { shareTip = false } }
                                    .frame(maxWidth: 420, alignment: .leading)
                                    .transition(.scale(scale: 0.9, anchor: .bottomLeading).combined(with: .opacity))
                            }
                            grid
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 120)
                .frame(maxWidth: 980)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)

            if !showsIntro {
                CreateMenu(isOpen: $menuOpen, zoom: zoom, pick: create) {
                    menuOpen = false
                    sheet = .settings
                }
            }
            #endif

            if showsIntro {
                IntroFlow {
                    withAnimation(.easeOut(duration: 0.25)) { seenIntro = true }
                }
                .transition(.opacity)
                .zIndex(10)
            }

            #if os(macOS)
            if let request = createPanel {
                // The trackers stay in view, a little dimmed, while the panel is open.
                Color.black.opacity(0.12)
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .zIndex(8)
                MacCreatePanel(store: store, request: request) { saved in
                    withAnimation(.spring(duration: 0.4, bounce: 0)) { createPanel = nil }
                    if saved, !hideGuide { nextGuide = GuideRequest(id: request.id); showNextGuide() }
                }
                .id(request.id)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                .transition(.move(edge: .trailing))
                .zIndex(9)
            }
            #endif
        }
        .background(Palette.paper.ignoresSafeArea())
        .cover(item: $editor, onDismiss: showNextGuide) { request in
            editorScreen(request) { saved in
                if saved, request.trackerID == nil, !hideGuide { nextGuide = GuideRequest(id: request.id) }
            }
        }
        .sheet(item: $sheet, onDismiss: showNextEditor) { sheet in
            switch sheet {
            case .library: LibraryView(pick: pickFromSheet)
            case .calendar: CalendarImportView(pick: pickFromSheet)
            case .cats: CatShowView()
            case .settings: SettingsView()
            case .occasion:
                if let occasion = SeasonalThemes.occasion() {
                    OccasionAnnouncement(occasion: occasion) { openSettingsNext() }
                }
            }
        }
        .sheet(item: $guide) { _ in
            AddWidgetGuide(cards: store.trackers.last.map { tracker in GuideCards { store.content(for: tracker, size: $0) } } ?? .sample) {
                hideGuide = true
            }
        }
        .confirmationDialog(
            "Delete “\(deleting?.title ?? "")”?", isPresented: .init(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            titleVisibility: .visible, presenting: deleting
        ) { tracker in
            Button("Delete", role: .destructive) { Task { await store.delete(id: tracker.id) } }
        } message: { tracker in
            Text(store.deleteNote(for: tracker.id))
        }
        .alert(
            store.failure ?? "", isPresented: .init(get: { store.failure != nil }, set: { if !$0 { store.failure = nil } })
        ) {
            Button("OK", role: .cancel) {}
        }
        .onChange(of: editor?.id) { _, id in
            if id != nil { shareTip = false }
        }
        .onChange(of: deleting?.id) { _, id in
            if id != nil { Task { await store.refreshWidgetCounts() } }
        }
        .task {
            await store.load()
            if !store.trackers.isEmpty { seenIntro = true }
            announceOccasion()
            await runLaunchArguments()
            offerShareTip()
        }
        .onOpenURL { url in
            Task { await openLink(url) }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task {
                    await store.load()
                    announceOccasion()
                    offerShareTip()
                }
            }
        }
    }

    // MARK: Grid

    private var emptyShelf: some View {
        EmptyShelf(templates: store.shelfTemplates, makeOwn: { menuOpen = true }) { template in
            open(EditorDraft(draft: template.draft), from: "template-\(template.id)")
        }
    }

    /// The phone editor zooms out of its card; the Mac gets a sheet laid out for a pointer.
    @ViewBuilder private func editorScreen(_ request: EditorRequest, finish: @escaping (Bool) -> Void) -> some View {
        // .id: every request is a fresh editor. Without it SwiftUI kept the last one's state,
        // so an unsaved draft came back (on its last step) the next time you tapped +.
        #if os(macOS)
        MacEditorView(store: store, request: request, finish: finish)
            .id(request.id)
        #else
        EditorView(store: store, request: request, finish: finish)
            .id(request.id)
            .zoomTransition(request.sourceID, in: zoom)
        #endif
    }

    private var grid: some View {
        // Redraw every minute, so numbers and fills stay live while the app is open.
        TimelineView(.everyMinute) { _ in
            CardGrid {
                ForEach(Array(store.trackers.enumerated()), id: \.element.id) { index, tracker in
                    card(tracker, index: index)
                }
            }
        }
        .motion(Motion.bouncy, value: store.trackers.map(\.id))
    }

    private func card(_ tracker: Tracker, index: Int) -> some View {
        let small = store.content(for: tracker, size: .small)
        let size = small.homeSize
        let content = size == .small ? small : store.content(for: tracker, size: size)
        return Button {
            open(EditorDraft(tracker: tracker), trackerID: tracker.id, from: tracker.id)
        } label: {
            LiveCard(content: content, size: size, index: index)
        }
        .buttonStyle(SquishStyle(scale: 0.96))
        .hoverLift()
        .zoomSource(tracker.id, in: zoom)
        .contextMenu {
            Button { open(EditorDraft(tracker: tracker), trackerID: tracker.id, from: tracker.id) } label: {
                Label("Edit", systemImage: "pencil")
            }
            Button { Task { await store.duplicate(tracker) } } label: {
                Label("Duplicate", systemImage: "plus.square.on.square")
            }
            ShareCardButton(content: content, size: size)
            Divider()
            Button(role: .destructive) { deleting = tracker } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        // Outside the card's clip and its long-press preview, half over the bottom edge.
        .overlay(alignment: .bottom) {
            // A big day: the card offers to share it, for that day only.
            if let day = bigDay(content, index: index), !usedBigDays.contains(bigDayKey(tracker)) {
                BigDayBadge(title: day, content: content, size: size) { useBigDay(tracker) }
                    .offset(y: 13)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .cardSpan(size)
        .arrive(index)
        .transition(.scale(scale: 0.6).combined(with: .opacity))
    }

    private func bigDay(_ content: WidgetContent, index: Int) -> String? {
        #if DEBUG
        if debugBigDay, index == 0 { return content.bigDay ?? "100 days to go" }
        #endif
        return content.bigDay
    }

    private func bigDayKey(_ tracker: Tracker) -> String {
        "\(tracker.id)|\(Date.now.formatted(.iso8601.year().month().day()))"
    }

    /// Hides that card's badge for the rest of the day (keeps only today's keys).
    private func useBigDay(_ tracker: Tracker) {
        let today = Date.now.formatted(.iso8601.year().month().day())
        let kept = usedBigDays.split(separator: ",").filter { $0.hasSuffix(today) }.map(String.init)
        withAnimation(Motion.snappy.delay(0.5)) {
            usedBigDays = (kept + [bigDayKey(tracker)]).joined(separator: ",")
        }
    }

    /// Joe's share tip, once: on a later open than the one where the first widget was made
    /// (that one already has the Home Screen guide), and never over something else.
    private func offerShareTip() {
        guard !seenShareTip, seenIntro, !store.trackers.isEmpty, editor == nil, sheet == nil, guide == nil else { return }
        seenShareTip = true
        withAnimation(Motion.bouncy.delay(0.6)) { shareTip = true }
    }

    // MARK: Navigation

    private func create(_ option: CreateOption) {
        menuOpen = false
        switch option {
        case .countdown: open(EditorDraft(kind: .countdown), from: CreateMenu.sourceID)
        case .timeSince: open(EditorDraft(kind: .timeSince), from: CreateMenu.sourceID)
        case .progress: open(EditorDraft(kind: .progress), from: CreateMenu.sourceID)
        #if os(macOS)
        // The Mac shows these as pages in the sidebar, not sheets.
        case .calendar: router.section = .calendar
        case .library: router.section = .library
        #else
        case .calendar: sheet = .calendar
        case .library: sheet = .library
        #endif
        }
    }

    private func open(_ draft: EditorDraft, trackerID: String? = nil, from source: String) {
        let request = EditorRequest(draft: draft, trackerID: trackerID, sourceID: source)
        #if os(macOS)
        if trackerID == nil {
            withAnimation(.spring(duration: 0.45, bounce: 0.1)) { createPanel = request }
            return
        }
        #endif
        editor = request
    }

    /// A widget tap: open that tracker in the editor.
    private func openLink(_ url: URL) async {
        // purrgets://template/christmas: straight into making that one (App Store event cards link here).
        if let templateID = AppLink.templateID(url) {
            await store.load()
            guard let template = store.templates.first(where: { $0.id == templateID }) else { return }
            seenIntro = true
            sheet = nil
            guide = nil
            open(EditorDraft(draft: template.draft), from: CreateMenu.sourceID)
            return
        }
        guard let id = AppLink.trackerID(url) else { return }
        await store.load()
        guard let tracker = store.tracker(id: id) else { return }
        sheet = nil
        guide = nil
        open(EditorDraft(tracker: tracker), trackerID: tracker.id, from: tracker.id)
    }

    private func pickFromSheet(_ draft: EditorDraft) {
        nextEditor = EditorRequest(draft: draft, trackerID: nil, sourceID: CreateMenu.sourceID)
        sheet = nil
    }

    /// Joe says the holidays (or the next occasion) have started: once per season. Never on a first
    /// open: only after the intro, once there's a widget to be dressed up, and not over the editor.
    private func announceOccasion() {
        guard seenIntro, !store.trackers.isEmpty, editor == nil, guide == nil, sheet == nil,
              SeasonalThemes.isOn, let occasion = SeasonalThemes.occasion() else { return }
        let key = OccasionAnnouncement.seenKey(occasion)
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        sheet = .occasion
    }

    private func openSettingsNext() {
        #if os(macOS)
        router.section = .settings
        #else
        nextSheet = .settings
        #endif
    }

    private func showNextEditor() {
        if let next = nextSheet {
            nextSheet = nil
            sheet = next
            return
        }
        editor = nextEditor
        nextEditor = nil
    }

    private func showNextGuide() {
        guide = nextGuide
        nextGuide = nil
    }

    /// The cat intro covers Home until it's done: on first launch (people who already have
    /// trackers are marked as having seen it), or when replayed from the cat show.
    private var showsIntro: Bool { store.isLoaded && !seenIntro }

    /// For automated screenshots: `--add-samples` fills an empty store, `--edit-first` opens the editor.
    private func runLaunchArguments() async {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--add-samples"), store.trackers.isEmpty {
            for template in store.templates {
                await store.save(id: TrackerKt.randomTrackerId(), draft: EditorDraft(draft: template.draft))
            }
        }
        if arguments.contains("--demo-data"), store.trackers.isEmpty {
            for draft in DemoData.drafts() {
                await store.save(id: TrackerKt.randomTrackerId(), draft: draft)
            }
        }
        if arguments.contains("--edit-first"), let first = store.trackers.first {
            open(EditorDraft(tracker: first), trackerID: first.id, from: first.id)
        }
        if arguments.contains("--new-countdown") { create(.countdown) }
        if arguments.contains("--new-dots") {
            var draft = EditorDraft(kind: .timeSince)
            draft.title = "Days since"
            draft.look = .dots
            draft.day = Calendar.current.date(byAdding: .day, value: -40, to: .now)!
            open(draft, from: CreateMenu.sourceID)
        }
        if arguments.contains("--guide") { guide = GuideRequest(id: "debug") }
        if arguments.contains("--cats") { sheet = .cats }
        if arguments.contains("--library") { sheet = .library }
        if arguments.contains("--render-share"), let first = store.trackers.first {
            // Writes the first tracker's share picture to tmp/share.png, to check it.
            let content = store.content(for: first, size: .small)
            if let data = CardShare.png(content, size: .small) {
                try? data.write(to: FileManager.default.temporaryDirectory.appending(path: "share.png"))
            }
        }
        #if os(iOS)
        if arguments.contains("--share-studio"), let first = store.trackers.first {
            CardShare.present(store.content(for: first, size: .small), size: .small)
        }
        #endif
        #if os(iOS)
        if arguments.contains("--render-share-shot") {
            ShareShotArt.render(store: store, to: FileManager.default.temporaryDirectory)
        }
        #endif
        if arguments.contains("--render-event") {
            EventArt.render(store: store, to: FileManager.default.temporaryDirectory)
        }
        if arguments.contains("--settings") {
            #if os(macOS)
            router.section = .settings
            #else
            sheet = .settings
            #endif
        }
        if arguments.contains("--menu") { menuOpen = true }
        if arguments.contains("--share-tip") { seenShareTip = false }
        if arguments.contains("--big-day") { debugBigDay = true; usedBigDays = "" }
        if arguments.contains("--intro") { seenIntro = false }
        if arguments.contains("--cat-show-off") { CatShow.isOn = false; WidgetCenter.shared.reloadAllTimelines() }
        if arguments.contains("--cat-show-on") { CatShow.isOn = true; WidgetCenter.shared.reloadAllTimelines() }
        if arguments.contains("--reload-widgets") { WidgetCenter.shared.reloadAllTimelines() }
        #endif
    }
}

// MARK: - Header

private struct HomeHeader: View {
    var count: Int
    /// Tapping the cat opens the cat show. Debug builds only.
    var openCats: () -> Void

    var body: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Date.now, format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(.rounded(14, .heavy))
                    .foregroundStyle(Palette.ink.opacity(0.5))
                Text("Purrgets")
                    .font(.rounded(40, .black))
                    .foregroundStyle(Palette.ink)
            }
            Spacer()
            BlinkingCat(size: 40)
                #if DEBUG
                .simultaneousGesture(TapGesture().onEnded(openCats))
                #endif
                .padding(.bottom, 4)
        }
        .padding(.top, Platform.isMac ? 8 : 12)
    }
}

