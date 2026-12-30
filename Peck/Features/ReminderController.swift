import AppKit
import SwiftUI

/// A small card in the top right corner that names the task at the top of the list, or says how many
/// are left. It stays until it's answered or the list is opened.
final class ReminderController {
    private unowned let model: AppModel
    private var panel: PeckPanel?
    private var timer: Timer?
    private var interval = 0

    init(model: AppModel) {
        self.model = model
    }

    func schedule(every minutes: Int) {
        guard minutes != interval else { return }
        interval = minutes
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

    /// The list or a card was just used, so count from now.
    func postpone() { restart() }

    private func remind() {
        model.renew()
        guard !model.preferences.isQuiet(atHour: Calendar.current.component(.hour, from: .now)) else { return }
        // Not over the open list, a card already showing, or an empty chair.
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        guard !model.isPanelOpen, panel == nil, idle < 300, let task = model.tasks.open.first else { return }
        show(task)
    }

    func dismiss() {
        panel?.orderOut(nil)
        panel = nil
    }

    /// Closed by hand, so the next card is a full interval away.
    private func close() {
        dismiss()
        postpone()
    }

    private func show(_ task: TodoTask) {
        dismiss()
        let count = model.tasks.open.count
        let namesTask = model.preferences.reminderContent == .topTask
        // A count stands for no single task, so there's nothing to tick off.
        let done: (() -> Void)? = namesTask ? { [weak self] in
            // It may have been ticked elsewhere since, and toggling would bring it back.
            if let self, model.tasks.task(task.id)?.doneAt == nil { model.tasks.toggle(task.id) }
            self?.close()
        } : nil
        let view = CardView(
            title: namesTask ? task.title : count == 1 ? "1 task left" : "\(count) tasks left",
            done: done,
            open: { [weak self] in self?.model.togglePanel() },
            dismiss: { [weak self] in self?.close() })
        let host = FirstClickHostingView(rootView: view)
        let size = host.fittingSize
        let panel = PeckPanel(size: size)
        panel.contentView = host
        panel.onCancel = { [weak self] in self?.close() }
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
    }
}

/// The card never has keyboard focus, so without this a first click would only focus it.
private final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private struct CardView: View {
    let title: String
    let done: (() -> Void)?
    let open: () -> Void
    let dismiss: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.headline)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                if let done {
                    Button("Done", action: done)
                        .buttonStyle(CardButtonStyle(prominent: true))
                }
                Button("Dismiss", action: dismiss)
            }
            .buttonStyle(CardButtonStyle())
        }
        .padding(12)
        .frame(width: 260, alignment: .leading)
        .background(ClearGlass(cornerRadius: 16, dim: 0.35, dark: scheme == .dark))
        .clipShape(.rect(cornerRadius: 16))
        // A click anywhere but the buttons opens the list.
        .contentShape(.rect(cornerRadius: 16))
        .onTapGesture(perform: open)
        .pointerStyle(.link)
        .accessibilityAction(named: "Open list", open)
    }
}

/// Equal widths across the card. Drawn by hand, as a tinted system button turns grey in a window
/// without keyboard focus.
private struct CardButtonStyle: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.medium))
            .lineLimit(1)
            .foregroundStyle(prominent ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5)
            .background(prominent ? AnyShapeStyle(.orange) : AnyShapeStyle(.primary.opacity(0.1)), in: .capsule)
            .contentShape(.capsule)
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
