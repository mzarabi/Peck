import Foundation
import Observation

@Observable
final class Preferences {
    @ObservationIgnored private let defaults: UserDefaults

    var appVisibility: AppVisibility { didSet { defaults.set(appVisibility.rawValue, forKey: "appVisibility") } }
    var openShortcut: Shortcut {
        didSet { defaults.set(try? JSONEncoder().encode(openShortcut), forKey: "openShortcut") }
    }

    /// The count of open tasks inside the menu bar ring.
    var showsNumber: Bool { didSet { defaults.set(showsNumber, forKey: "showsNumber") } }
    /// The hour a new day begins, so that a late night still counts as today.
    var dayStartHour: Int { didSet { defaults.set(dayStartHour, forKey: "dayStartHour") } }

    /// Minutes between reminders. 0 is off.
    var reminderMinutes: Int { didSet { defaults.set(reminderMinutes, forKey: "reminderMinutes") } }

    /// What the card says. The count keeps task titles off the screen.
    var reminderContent: ReminderContent {
        didSet { defaults.set(reminderContent.rawValue, forKey: "reminderContent") }
    }

    /// No reminders from `quietFrom` until `quietTo`, which may be the next morning.
    var quietHours: Bool { didSet { defaults.set(quietHours, forKey: "quietHours") } }
    var quietFrom: Int { didSet { defaults.set(quietFrom, forKey: "quietFrom") } }
    var quietTo: Int { didSet { defaults.set(quietTo, forKey: "quietTo") } }

    func isQuiet(atHour hour: Int) -> Bool {
        guard quietHours else { return false }
        return quietFrom <= quietTo ? (quietFrom..<quietTo).contains(hour) : hour >= quietFrom || hour < quietTo
    }

    /// ⌃J and ⌃K move through the list, ⇧J and ⇧K reorder it.
    var vimKeys: Bool { didSet { defaults.set(vimKeys, forKey: "vimKeys") } }

    /// The shortcut field that's waiting for keys. The global hotkey is released meanwhile. Not saved.
    var activeRecorder: UUID?
    var isRecordingShortcut: Bool { activeRecorder != nil }

    static let defaultOpenShortcut = Shortcut.controlOptionCommand(keyCode: 35, label: "P")

    /// There's only one shortcut, so nothing can clash with it.
    func isShortcutTaken(_ candidate: Shortcut, replacing current: Shortcut) -> Bool { false }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        func number(_ key: String, _ fallback: Int) -> Int { defaults.object(forKey: key) as? Int ?? fallback }
        func flag(_ key: String, _ fallback: Bool) -> Bool { defaults.object(forKey: key) as? Bool ?? fallback }
        appVisibility = defaults.string(forKey: "appVisibility").flatMap(AppVisibility.init(rawValue:)) ?? .menuBar
        openShortcut = defaults.data(forKey: "openShortcut")
            .flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) } ?? Self.defaultOpenShortcut
        showsNumber = flag("showsNumber", true)
        dayStartHour = min(max(number("dayStartHour", 4), 0), 23)
        reminderMinutes = max(number("reminderMinutes", 30), 0)
        reminderContent = defaults.string(forKey: "reminderContent").flatMap(ReminderContent.init(rawValue:)) ?? .topTask
        quietHours = flag("quietHours", false)
        vimKeys = flag("vimKeys", false)
        quietFrom = min(max(number("quietFrom", 18), 0), 23)
        quietTo = min(max(number("quietTo", 9), 0), 23)
    }
}
