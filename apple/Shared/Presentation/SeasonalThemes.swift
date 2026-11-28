import Foundation
import SharedLogic

/// The app's one switch for seasonal decorations. On by default: during an occasion every
/// widget dresses up, old ones too, in a look we pick. Kept as a flag file in the App Group so
/// the widgets read the same answer as the app.
enum SeasonalThemes {
    /// The flag in the App Group. Nil without a group (unit tests): then the switch reads as on.
    private static let offFlag: URL? = {
        let group = Bundle.main.object(forInfoDictionaryKey: "PurrgetsAppGroup") as? String ?? ""
        guard !group.isEmpty, FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) != nil else { return nil }
        return Purrgets.folder.appendingPathComponent("seasonal-themes-off")
    }()

    static var isOn: Bool {
        get { offFlag.map { !FileManager.default.fileExists(atPath: $0.path) } ?? true }
        set {
            guard let offFlag else { return }
            if newValue {
                try? FileManager.default.removeItem(at: offFlag)
            } else {
                FileManager.default.createFile(atPath: offFlag.path, contents: Data())
            }
        }
    }

    /// The occasion on today, whether or not the switch is on.
    static func occasion(on date: Date = .now, calendar: Calendar = .current) -> CardOccasion? {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let day = Kotlinx_datetimeLocalDate(year: Int32(parts.year!), month: Int32(parts.month!), day: Int32(parts.day!))
        return OccasionCalendar.shared.on(date: day).flatMap(CardOccasion.init)
    }

    /// Which of the occasion's looks a tracker wears: picked by us, the same every time for one
    /// tracker, so a screen of widgets isn't all alike and nothing flickers between redraws.
    static func look(for trackerID: String, count: Int) -> Int {
        guard count > 1 else { return 0 }
        // FNV-1a: stable across launches, unlike hashValue.
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in trackerID.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return Int(hash % UInt64(count))
    }
}
