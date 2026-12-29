import AppKit
import SwiftUI

/// A small card in the top right corner that says how many tasks are left.
final class ReminderController {
    private unowned let model: AppModel
    private var panel: PeckPanel?
    private var timer: Timer?
    private var hideTask: Task<Void, Never>?
    private var interval = 0
    private var snoozeTimer: Timer?

    init(model: AppModel) {
        self.model = model
    }

    func schedule(every minutes: Int) {
        guard minutes != interval else { return }
        interval = minutes
        snoozeTimer?.invalidate()
        snoozeTimer = nil
        restart()
    }

    private func restart() {
        timer?.invalidate()
        timer = nil
        guard interval > 0 else { return }
        timer = Timer.scheduledTimer(withTimeInterval: Double(interval) * 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.remind() }
        }
    }

    /// Nothing for an hour, then a card and the usual rhythm again.
    private func snooze() {
        dismiss()
        timer?.invalidate()
        timer = nil
        snoozeTimer?.invalidate()
        snoozeTimer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.snoozeTimer = nil
                self?.restart()
                self?.remind()
            }
        }
    }

    private func remind() {
        model.renew()
        guard !model.preferences.isQuiet(atHour: Calendar.current.component(.hour, from: .now)) else { return }
        // Not over the open list, a card already showing, or an empty chair.
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        guard !model.isPanelOpen, panel == nil, idle < 300, !model.tasks.open.isEmpty else { return }
        show()
    }

    func dismiss() {
        hideTask?.cancel()
        panel?.orderOut(nil)
        panel = nil
    }

    private func show() {
        dismiss()
        let view = CardView(
            count: model.tasks.open.count,
            open: { [weak self] in self?.model.togglePanel() },
            snooze: { [weak self] in self?.snooze() },
            dismiss: { [weak self] in self?.dismiss() })
        let host = FirstClickHostingView(rootView: view)
        let size = host.fittingSize
        let panel = PeckPanel(size: size)
        panel.contentView = host
        panel.onCancel = { [weak self] in self?.dismiss() }
        guard let visible = NSScreen.main?.visibleFrame else { return }
        let target = NSPoint(x: visible.maxX - size.width - 12, y: visible.maxY - size.height - 12)
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        panel.setFrameOrigin(NSPoint(x: target.x + (still ? 0 : size.width + 12), y: target.y))
        self.panel = panel
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = still ? 0 : 0.25
            panel.animator().setFrame(NSRect(origin: target, size: size), display: true)
        }
        hideTask = Task { [weak self] in
            // Stays while the pointer is on it.
            repeat {
                try? await Task.sleep(for: .seconds(8))
                if Task.isCancelled { return }
            } while self?.panel?.frame.contains(NSEvent.mouseLocation) == true
            self?.dismiss()
        }
    }
}

/// The card never has keyboard focus, so without this a first click would only focus it.
private final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private struct CardView: View {
    let count: Int
    let open: () -> Void
    let snooze: () -> Void
    let dismiss: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(count == 1 ? "1 task left" : "\(count) tasks left").font(.headline)
                Spacer()
                Button(action: dismiss) { Image(systemName: "xmark") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .pointerStyle(.link)
                    .accessibilityLabel("Close")
            }
            HStack(spacing: 8) {
                Button("Open list", action: open)
                Button("Snooze 1 hour", action: snooze)
            }
            .controlSize(.small)
            .pointerStyle(.link)
        }
        .padding(16)
        .frame(width: 220)
        .background(ClearGlass(cornerRadius: 16, dim: 0.35, dark: scheme == .dark))
        .clipShape(.rect(cornerRadius: 16))
    }
}
