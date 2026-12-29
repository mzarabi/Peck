import ServiceManagement
import SwiftUI

struct GeneralSettingsView: View {
    @Bindable var preferences: Preferences
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginItemError: String?

    var body: some View {
        SettingsPage {
            SettingsSection(title: "Startup") {
                SettingsRow(.launchAtLogin, subtitle: loginItemError) {
                    SettingsSwitch(isOn: $launchAtLogin)
                        .onChange(of: launchAtLogin) { _, enabled in setLaunchAtLogin(enabled) }
                }
                SettingsRow(
                    .appVisibility,
                    subtitle: preferences.appVisibility == .hidden
                        ? "Reopen Peck from Finder to get back here." : nil
                ) {
                    Picker("", selection: $preferences.appVisibility) {
                        ForEach(AppVisibility.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .settingsMenu()
                }
            }

            SettingsSection(title: "Shortcut") {
                SettingsRow(.openShortcut) {
                    ShortcutRecorder(
                        preferences: preferences, shortcut: $preferences.openShortcut,
                        defaultValue: Preferences.defaultOpenShortcut)
                }
                SettingsRow(.vimKeys) { SettingsSwitch(isOn: $preferences.vimKeys) }
            }
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginItemError = nil
        } catch {
            loginItemError = error.localizedDescription
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}
