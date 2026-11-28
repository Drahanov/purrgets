import Foundation
import Observation
import SharedLogic

/// One editor session: a new tracker (blank, template, calendar event) or an existing one.
@MainActor
@Observable
final class EditorViewModel {
    enum Phase: Equatable {
        case editing
        case saving
        /// Saved: the cat hops onto the card before the editor closes.
        case saved
    }

    var draft: EditorDraft {
        didSet { if draft.title != oldValue.title, !draft.isTitleEmpty { titleMissing = false } }
    }
    var previewSize: CardSize = .small
    private(set) var phase: Phase = .editing
    private(set) var titleMissing = false
    private(set) var rangeInvalid = false
    /// Bumped on every failed save, so the title field shakes each time.
    private(set) var shakes = 0
    /// Storage failed: the editor stays open with the draft and shows an alert.
    var saveFailed = false

    let trackerID: String
    let isNew: Bool
    private let store: TrackerStore

    init(store: TrackerStore, draft: EditorDraft, trackerID: String? = nil) {
        self.store = store
        self.draft = draft
        self.trackerID = trackerID ?? TrackerKt.randomTrackerId()
        isNew = trackerID == nil
        previewSize = Self.bestSize(for: draft.look)
    }

    func content(size: CardSize) -> WidgetContent {
        Self.posed(store.content(for: draft, id: trackerID, size: size), draft.look)
    }

    /// The same tracker drawn in another style, for the style picker thumbnails.
    func content(look: EditorDraft.Look, size: CardSize = .small) -> WidgetContent {
        var other = draft
        other.look = look
        return Self.posed(store.content(for: other, id: trackerID, size: size), look)
    }

    /// The occasion on right now, whatever this draft's own choice is (nil: no season on).
    var occasionNow: CardOccasion? {
        var dressed = draft
        dressed.decorations = true
        return store.content(for: dressed, id: trackerID, size: .small).occasion
    }

    /// The card with one decoration choice: nil is plain, a number is that look.
    func content(decoration: Int?) -> WidgetContent {
        var other = draft
        other.decorations = decoration != nil
        other.decorationStyle = decoration ?? 0
        return Self.posed(store.content(for: other, id: trackerID, size: .small), draft.look)
    }

    func setDecoration(_ choice: Int?) {
        draft.decorations = choice != nil
        draft.decorationStyle = choice ?? 0
    }

    /// In the editor Joe holds one pose per style, so the big preview and its style thumbnail
    /// always match and don't change with the clock. No cat when visits are off.
    private static func posed(_ content: WidgetContent, _ look: EditorDraft.Look) -> WidgetContent {
        var card = content
        guard card.cameo != nil else { return card }
        switch look {
        case .number: card.cameo = .init(pose: .paws)
        case .ring: card.cameo = .init(pose: .tall)
        case .dots: card.cameo = .init(pose: .hang)
        case .bar: card.cameo = .init(pose: .walk)
        case .longCat: card.cameo = nil
        }
        return card
    }

    func setKind(_ kind: EditorDraft.Kind) {
        draft.setKind(kind)
    }

    func setLook(_ look: EditorDraft.Look) {
        draft.look = look
        // Wide styles read better in Medium; switch the preview there, but never back on its own.
        if previewSize == .small, Self.bestSize(for: look) == .medium { previewSize = .medium }
    }

    var sizes: [CardSize] {
        Platform.isMac ? [.small, .medium] : [.small, .medium, .rectangular]
    }

    /// Returns true when saved.
    func save() async -> Bool {
        guard phase == .editing else { return false }
        phase = .saving
        switch await store.save(id: trackerID, draft: draft) {
        case .saved:
            titleMissing = false
            rangeInvalid = false
            phase = .saved
            return true
        case .invalid(let errors):
            titleMissing = errors.contains(.emptytitle)
            rangeInvalid = errors.contains(.rangeendsbeforestart)
            shakes += 1
        case .failed:
            saveFailed = true
        }
        phase = .editing
        return false
    }

    /// The create flow checks the name before leaving its first step. Returns true when it's fine.
    func checkTitle() -> Bool {
        guard draft.isTitleEmpty else { return true }
        titleMissing = true
        shakes += 1
        return false
    }

    var deleteNote: String { store.deleteNote(for: trackerID) }

    func refreshWidgetCounts() async {
        await store.refreshWidgetCounts()
    }

    func delete() async {
        await store.delete(id: trackerID)
    }

    private static func bestSize(for look: EditorDraft.Look) -> CardSize {
        look == .longCat || look == .bar ? .medium : .small
    }
}
