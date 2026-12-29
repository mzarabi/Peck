import SwiftUI

private struct OptionPicker: View {
    @Binding var value: Int
    let options: [Int]
    let title: (Int) -> String

    var body: some View {
        Picker("", selection: $value) {
            ForEach(options, id: \.self) { Text(title($0)).tag($0) }
        }
        .labelsHidden()
        .settingsMenu()
    }
}

struct TasksSettingsView: View {
    @Bindable var preferences: Preferences
    let tasks: TaskList

    var body: some View {
        SettingsPage {
            SettingsSection(title: "Menu bar") {
                SettingsRow(.showsNumber) { SettingsSwitch(isOn: $preferences.showsNumber) }
            }
            SettingsSection(title: "Daily fresh start") {
                SettingsRow(.freshStart) { SettingsSwitch(isOn: $preferences.freshStart) }
                SettingsRow(.dayStartHour) {
                    OptionPicker(value: $preferences.dayStartHour, options: Array(0...12)) {
                        Calendar.current.date(bySettingHour: $0, minute: 0, second: 0, of: .now)?
                            .formatted(date: .omitted, time: .shortened) ?? "\($0):00"
                    }
                }
                .settingsEnabled(preferences.freshStart)
            }
            SettingsSection(title: "Finished") {
                SettingsRow(.clearFinished) {
                    Button("Delete \(tasks.finished.count)…", action: confirmClear)
                        .disabled(tasks.finished.isEmpty)
                }
            }
        }
    }

    private func confirmClear() {
        let alert = NSAlert()
        alert.messageText = "Delete all finished tasks?"
        alert.informativeText = "You can't undo this."
        alert.addButton(withTitle: "Delete")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn { tasks.clearFinished() }
    }
}

struct RemindersSettingsView: View {
    @Bindable var preferences: Preferences

    var body: some View {
        SettingsPage {
            SettingsSection(title: "Reminders") {
                SettingsRow(.reminderMinutes) {
                    OptionPicker(value: $preferences.reminderMinutes, options: [0, 15, 30, 60, 120]) {
                        $0 == 0 ? "Never" : "Every \($0) minutes"
                    }
                }
            }
        }
    }
}
