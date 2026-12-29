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

private func hourTitle(_ hour: Int) -> String {
    Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: .now)?
        .formatted(date: .omitted, time: .shortened) ?? "\(hour):00"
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
                    OptionPicker(value: $preferences.dayStartHour, options: Array(0...12), title: hourTitle)
                }
                .settingsEnabled(preferences.freshStart)
            }
            SettingsSection(title: "Finished") {
                SettingsRow(.clearFinished) {
                    Button("Delete \(tasks.clearable.count)…", action: confirmClear)
                        .disabled(tasks.clearable.isEmpty)
                }
            }
        }
    }

    private func confirmClear() {
        let alert = NSAlert()
        alert.messageText = "Delete all finished tasks?"
        alert.informativeText = "You can't undo this. Repeating tasks stay."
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
            SettingsSection(title: "Quiet hours") {
                SettingsRow(.quietHours) { SettingsSwitch(isOn: $preferences.quietHours) }
                SettingsRow(.quietFrom) {
                    OptionPicker(value: $preferences.quietFrom, options: Array(0...23), title: hourTitle)
                }
                .settingsEnabled(preferences.quietHours)
                SettingsRow(.quietTo) {
                    OptionPicker(value: $preferences.quietTo, options: Array(0...23), title: hourTitle)
                }
                .settingsEnabled(preferences.quietHours)
            }
            .settingsEnabled(preferences.reminderMinutes > 0)
        }
    }
}
