import AppIntents
import SharedLogic

/// A tracker as the widget's settings see it: just an id and a title.
/// iOS stores the id per widget and hands it back on every refresh.
struct TrackerEntity: AppEntity {
    let id: String
    let title: String

    /// Edit Widget shows the type's name while nothing is picked, so it reads "Tracker  Choose".
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Choose"
    static var defaultQuery = TrackerQuery()

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(title)") }

    /// Stand-in shown before a tracker is picked. Not in the options list.
    static let choose = TrackerEntity(id: "choose", title: "Choose")
}

/// The options list in "Edit Widget": read from trackers.json through Kotlin.
struct TrackerQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [TrackerEntity] {
        try await ([TrackerEntity.choose] + all()).filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [TrackerEntity] {
        try await all()
    }

    /// iOS shows "Tracker   Tracker" while nothing is picked and the empty text can't be changed.
    /// So a new widget starts on a stand-in "Choose" entry: the row reads "Tracker   Choose".
    /// Its id matches no tracker, so the widget still shows "pick a tracker".
    func defaultResult() async -> TrackerEntity? {
        .choose
    }

    private func all() async throws -> [TrackerEntity] {
        try await Purrgets.container.listTrackers.invoke().map { TrackerEntity(id: $0.id, title: $0.title) }
    }
}

struct SelectTrackerIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Choose a tracker"
    static var description = IntentDescription("The tracker this widget shows.")

    @Parameter(title: "Tracker")
    var tracker: TrackerEntity?
}
