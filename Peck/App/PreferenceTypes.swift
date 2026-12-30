import Foundation

nonisolated enum AppVisibility: String, CaseIterable, Identifiable, Sendable {
    case menuBar, menuBarAndDock, dock, hidden

    var id: String { rawValue }

    var title: String {
        switch self {
        case .menuBar: "Menu bar only"
        case .menuBarAndDock: "Menu bar and Dock"
        case .dock: "Dock only"
        case .hidden: "Neither"
        }
    }

    var showsMenuBar: Bool { self == .menuBar || self == .menuBarAndDock }
    var showsDock: Bool { self == .dock || self == .menuBarAndDock }
}

nonisolated enum ReminderContent: String, CaseIterable, Identifiable, Sendable {
    case topTask, taskCount

    var id: String { rawValue }

    var title: String {
        switch self {
        case .topTask: "Top task"
        case .taskCount: "Number of tasks"
        }
    }
}
