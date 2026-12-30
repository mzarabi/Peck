import SwiftUI

struct SettingsItem: Hashable {
    let tab: SettingsTab
    let section: String
    let title: String
    var subtitle: String?
    var keywords = ""

    func matches(_ query: String) -> Bool {
        SettingsSearch.matches(query, in: [section, title, subtitle ?? "", keywords])
    }
}

enum SettingsSearch {
    /// Every word you typed has to start a word in the text, so "space" finds "Spaces" but not "monospaced".
    static func matches(_ query: String, in fields: [String]) -> Bool {
        let wanted = words(query)
        guard !wanted.isEmpty else { return true }
        let available = fields.flatMap(words)
        return wanted.allSatisfy { word in available.contains { $0.hasPrefix(word) } }
    }

    private static func words(_ text: String) -> [String] {
        text.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
    }
}

extension ContainerValues {
    @Entry var settingsItem: SettingsItem?
}

extension EnvironmentValues {
    @Entry var settingsQuery = ""
}

extension SettingsTab {
    func matches(_ query: String) -> Bool {
        titleMatches(query)
            || SettingsSearch.matches(query, in: [keywords])
            || SettingsItem.all.contains { $0.tab == self && $0.matches(query) }
    }

    func titleMatches(_ query: String) -> Bool {
        SettingsSearch.matches(query, in: [title])
    }
}

extension SettingsItem {
    static let launchAtLogin = SettingsItem(
        tab: .general, section: "Startup", title: "Launch at login", keywords: "startup")
    static let appVisibility = SettingsItem(
        tab: .general, section: "Startup", title: "Show Peck in", keywords: "dock menu bar hidden reopen from finder")
    static let openShortcut = SettingsItem(
        tab: .general, section: "Shortcut", title: "Open Peck", keywords: "hotkey keyboard shortcut")

    static let vimKeys = SettingsItem(
        tab: .general, section: "Shortcut", title: "Vim keys",
        subtitle: "⌃J and ⌃K move through the list, ⇧J and ⇧K reorder.", keywords: "keyboard movement hjkl")

    static let showsNumber = SettingsItem(
        tab: .tasks, section: "Menu bar", title: "Show the number in the ring", keywords: "count badge icon")
    static let dayStartHour = SettingsItem(
        tab: .tasks, section: "Daily fresh start", title: "A new day starts at",
        subtitle: "Finished tasks move to history. Unfinished ones stay.", keywords: "daily reset hour time morning done")
    static let clearFinished = SettingsItem(
        tab: .tasks, section: "Finished", title: "Delete finished tasks",
        subtitle: "Tasks are saved on this Mac only.", keywords: "clear history erase")

    static let reminderMinutes = SettingsItem(
        tab: .reminders, section: "Reminders", title: "Remind me of my tasks",
        subtitle: "A card in the top right corner, once you've left the list alone.", keywords: "nudge interval often")
    static let reminderContent = SettingsItem(
        tab: .reminders, section: "Reminders", title: "The card shows",
        subtitle: "The number keeps task titles off your screen.", keywords: "content title count private screen sharing")
    static let quietHours = SettingsItem(
        tab: .reminders, section: "Quiet hours", title: "Pause reminders", keywords: "quiet evening night focus mute")
    static let quietFrom = SettingsItem(
        tab: .reminders, section: "Quiet hours", title: "From", keywords: "quiet start")
    static let quietTo = SettingsItem(
        tab: .reminders, section: "Quiet hours", title: "Until", keywords: "quiet end")
    static let all: [SettingsItem] = [
        launchAtLogin, appVisibility, openShortcut, vimKeys, showsNumber, dayStartHour, clearFinished,
        reminderMinutes, reminderContent, quietHours, quietFrom, quietTo,
    ]
}
