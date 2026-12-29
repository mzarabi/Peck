import AppKit

/// The menu bar item: a ring of today's progress around the number of tasks left.
/// A click opens the list; a right click opens a menu.
final class StatusItemController: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private unowned let model: AppModel

    init(model: AppModel) {
        self.model = model
        super.init()
        if let button = item.button {
            button.target = self
            button.action = #selector(clicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.imagePosition = .imageOnly
            button.setAccessibilityLabel("Peck")
        }
        render()
        // A new day empties the progress ring without anything else changing.
        let daily = Timer(timeInterval: 300, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
        RunLoop.main.add(daily, forMode: .common)
    }

    /// Where the list drops down from. `nil` when the icon is hidden.
    var anchor: NSRect? {
        guard item.isVisible, let button = item.button, let window = button.window else { return nil }
        return window.convertToScreen(button.convert(button.bounds, to: nil))
    }

    private func render() {
        withObservationTracking {
            update()
        } onChange: { [weak self] in
            Task { @MainActor in self?.render() }
        }
    }

    private func update() {
        let visible = model.preferences.appVisibility.showsMenuBar
        if item.isVisible != visible { item.isVisible = visible }
        let open = model.tasks.open.count
        let start = TaskList.dayStart(for: .now, hour: model.preferences.dayStartHour)
        let doneToday = model.tasks.finished.filter { $0.doneAt ?? .distantPast >= start }.count
        item.button?.image = MenuBarRing.image(
            open: open, doneToday: doneToday, showsNumber: model.preferences.showsNumber)
        item.button?.setAccessibilityValue("\(open) left")
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showMenu()
        } else {
            model.togglePanel()
        }
    }

    private func showMenu() {
        let menu = NSMenu()
        add(to: menu, "Open Peck", #selector(open))
        menu.addItem(.separator())
        add(to: menu, "Settings…", #selector(showSettings), key: ",")
        menu.addItem(.separator())
        add(to: menu, "Quit Peck", #selector(quit), key: "q")
        // Attached only for this click, so a left click keeps opening the list.
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }

    private func add(to menu: NSMenu, _ title: String, _ action: Selector, key: String = "") {
        menu.addItem(withTitle: title, action: action, keyEquivalent: key).target = self
    }

    @objc private func open() { model.togglePanel() }
    @objc private func showSettings() { model.showSettings() }
    @objc private func quit() { NSApp.terminate(nil) }
}
