import AppKit
import SwiftUI

/// Takes keyboard focus without activating Peck, so the app in front stays in front.
final class PeckPanel: NSPanel {
    var onCancel: () -> Void = {}
    /// Sees each key press first. Returning `true` uses it up.
    var onKey: (NSEvent) -> Bool = { _ in false }

    override var canBecomeKey: Bool { true }

    convenience init(size: NSSize) {
        self.init(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
                  backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
    }

    override func cancelOperation(_ sender: Any?) { onCancel() }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, !event.modifierFlags.contains(.command), onKey(event) { return }
        super.sendEvent(event)
    }

    /// The editing shortcuts normally come from the Edit menu, which an inactive app doesn't get.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.type == .keyDown, event.modifierFlags.contains(.command), onKey(event) { return true }
        if super.performKeyEquivalent(with: event) { return true }
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        let action: Selector? = switch (event.charactersIgnoringModifiers?.lowercased(), flags) {
        case ("x", .command): #selector(NSText.cut(_:))
        case ("c", .command): #selector(NSText.copy(_:))
        case ("v", .command): #selector(NSText.paste(_:))
        case ("a", .command): #selector(NSText.selectAll(_:))
        case ("z", .command): Selector(("undo:"))
        case ("z", [.command, .shift]): Selector(("redo:"))
        default: nil
        }
        guard let action else { return false }
        return NSApp.sendAction(action, to: nil, from: self)
    }
}

/// The list, dropped down under the menu bar icon.
final class PanelController: NSObject, NSWindowDelegate {
    private unowned let model: AppModel
    private var panel: PeckPanel?
    private var closedAt = Date.distantPast

    init(model: AppModel) {
        self.model = model
    }

    var isVisible: Bool { panel != nil }

    func toggle(under anchor: NSRect?) {
        if panel != nil { return close() }
        // A click on the menu bar icon takes focus from the panel, closing it just before this
        // runs. That click mustn't open it again.
        if Date.now.timeIntervalSince(closedAt) < 0.25, NSApp.currentEvent?.type == .leftMouseUp { return }
        show(under: anchor)
    }

    private func show(under anchor: NSRect?) {
        let size = PanelView.size
        let panel = PeckPanel(size: size)
        panel.delegate = self
        panel.onCancel = { [weak self] in self?.close() }
        let state = PanelState(model: model)
        panel.onKey = { [weak panel] event in
            state.handle(event, in: panel?.firstResponder as? NSTextView)
        }
        let host = NSHostingView(rootView: PanelView(model: model, state: state) { [weak panel] height in
            // Grows and shrinks downward, staying under the menu bar.
            guard let panel, panel.frame.height != height else { return }
            var frame = panel.frame
            frame.origin.y = frame.maxY - height
            frame.size.height = height
            panel.setFrame(frame, display: true)
            panel.invalidateShadow()
        })
        // The window is sized from the reported height, not by the hosting view.
        host.sizingOptions = []
        panel.contentView = host
        let screen = NSScreen.screens.first { screen in anchor.map { screen.frame.intersects($0) } ?? false } ?? NSScreen.main
        if let visible = screen?.visibleFrame {
            // With the icon hidden it opens near the top middle of the screen.
            let x = anchor.map { $0.midX - size.width / 2 } ?? visible.midX - size.width / 2
            panel.setFrameOrigin(NSPoint(
                x: min(max(x, visible.minX + 8), visible.maxX - size.width - 8),
                y: visible.maxY - size.height - 5))
        }
        self.panel = panel
        panel.makeKeyAndOrderFront(nil)
    }

    func close() {
        guard let closing = panel else { return }
        panel = nil
        closedAt = .now
        closing.orderOut(nil)
        model.tasks.removeEmpty()
        model.listClosed()
    }

    func windowDidResignKey(_ notification: Notification) {
        close()
    }
}
