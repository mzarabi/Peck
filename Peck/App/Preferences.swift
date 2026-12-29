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
    var freshStart: Bool { didSet { defaults.set(freshStart, forKey: "freshStart") } }
    /// The hour a new day begins, so that a late night still counts as today.
    var dayStartHour: Int { didSet { defaults.set(dayStartHour, forKey: "dayStartHour") } }

    /// Minutes between reminders. 0 is off.
    var reminderMinutes: Int { didSet { defaults.set(reminderMinutes, forKey: "reminderMinutes") } }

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
        freshStart = flag("freshStart", true)
        dayStartHour = min(max(number("dayStartHour", 4), 0), 23)
        reminderMinutes = max(number("reminderMinutes", 30), 0)
    }
}
