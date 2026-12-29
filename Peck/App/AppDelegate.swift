import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: AppModel?
    private var terminationSignal: DispatchSourceSignal?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Unit tests run inside the app. They must not read the real tasks or take the hotkey.
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        quitCleanlyOnSIGTERM()
        let model = AppModel()
        self.model = model
        model.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        model?.stop()
    }

    /// `pkill` (as `make run` uses) would otherwise skip `applicationWillTerminate`.
    private func quitCleanlyOnSIGTERM() {
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler { MainActor.assumeIsolated { NSApp.terminate(nil) } }
        source.resume()
        terminationSignal = source
    }

    /// Launching the app again (Finder, Spotlight) opens Settings. That's the way back in when
    /// the menu bar icon is hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        model?.showSettings()
        return true
    }

    /// With the menu bar icon off, the Dock menu is the way to the list.
    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        menu.addItem(withTitle: "Open Peck", action: #selector(openPeck), keyEquivalent: "").target = self
        return menu
    }

    @objc private func openPeck() { model?.togglePanel() }
}
