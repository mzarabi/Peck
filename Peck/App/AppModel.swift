import AppKit
import Observation

/// Owns the pieces and connects them.
@Observable
final class AppModel {
    let preferences: Preferences
    let tasks: TaskList

    @ObservationIgnored private let hotkey = GlobalHotkey(id: 1)
    @ObservationIgnored private var statusItem: StatusItemController?
    @ObservationIgnored private var renewTimer: Timer?
    @ObservationIgnored private lazy var panel = PanelController(model: self)
    @ObservationIgnored private lazy var reminders = ReminderController(model: self)

    @ObservationIgnored private lazy var settingsWindow: SettingsWindowController = {
        let controller = SettingsWindowController(model: self)
        controller.onVisibilityChange = { [weak self] open in
            self?.settingsOpen = open
            self?.applyDockVisibility()
        }
        return controller
    }()
    /// Settings gets a Dock icon while it's open, even when the app is menu bar only.
    @ObservationIgnored private var settingsOpen = false

    init(store: TaskStore = .standard, preferences: Preferences = Preferences()) {
        self.preferences = preferences
        tasks = TaskList(store: store)
    }

    func start() {
        renew()
        let timer = Timer(timeInterval: 300, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.renew() }
        }
        RunLoop.main.add(timer, forMode: .common)
        renewTimer = timer
        statusItem = StatusItemController(model: self)
        hotkey.onPress = { [weak self] in self?.togglePanel() }
        observe { [weak self] in
            guard let self else { return }
            hotkey.register(preferences.isRecordingShortcut ? nil : preferences.openShortcut)
        }
        observe { [weak self] in self?.applyDockVisibility() }
        observe { [weak self] in
            guard let self else { return }
            reminders.schedule(every: preferences.reminderMinutes)
        }
    }

    func stop() {
        tasks.removeEmpty()
    }

    /// Brings back repeating tasks that are due, and ones put off until today.
    func renew() {
        tasks.returnPutOff(dayStartHour: preferences.dayStartHour)
        tasks.renewRepeating(dayStartHour: preferences.dayStartHour)
    }

    func togglePanel() {
        renew()
        reminders.dismiss()
        panel.toggle(under: statusItem?.anchor)
    }

    var isPanelOpen: Bool { panel.isVisible }

    func listClosed() { reminders.postpone() }

    func showSettings(tab: SettingsTab? = nil) {
        panel.close()
        settingsWindow.show(tab: tab)
    }

    // MARK: Plumbing

    /// Runs `apply` now, and again whenever an observable value it read changes.
    private func observe(_ apply: @escaping @MainActor () -> Void) {
        withObservationTracking {
            apply()
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe(apply) }
        }
    }

    /// The app is an `LSUIElement`, so it starts without a Dock icon, except while Settings is
    /// open. Switching policy while Settings is open hides the window as the app deactivates, so
    /// bring it back.
    private func applyDockVisibility() {
        let policy: NSApplication.ActivationPolicy = preferences.appVisibility.showsDock || settingsOpen ? .regular : .accessory
        guard NSApp.activationPolicy() != policy else { return }
        NSApp.setActivationPolicy(policy)
        if settingsOpen {
            NSApp.activate()
            settingsWindow.window?.makeKeyAndOrderFront(nil)
        }
    }
}
