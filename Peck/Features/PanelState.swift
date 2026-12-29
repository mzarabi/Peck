import AppKit
import Carbon.HIToolbox
import Observation

/// What the open list is pointing at, and what the keyboard does to it. The new-task field keeps
/// the keyboard throughout; a selected row only borrows the keys that act on it.
@Observable
final class PanelState {
    enum Key: Equatable {
        case up, down, vimMoveUp, vimMoveDown, moveUp, moveDown, space, enter, delete, escape, openLink, undo, paste, settings, typing
    }

    var selected: TodoTask.ID?
    /// The task whose text is being edited.
    var editing: TodoTask.ID?
    /// History is showing in place of the list.
    var showsHistory = false
    @ObservationIgnored private let model: AppModel

    init(model: AppModel) {
        self.model = model
    }

    /// The finished tasks, split at the start of today.
    var finished: (today: [TodoTask], history: [TodoTask]) {
        let all = model.tasks.finished
        let start = TaskList.dayStart(for: .now, hour: model.preferences.dayStartHour)
        return (all.filter { $0.doneAt ?? .distantPast >= start }, all.filter { $0.doneAt ?? .distantPast < start })
    }

    func toggleHistory() {
        showsHistory.toggle()
        selected = nil
        editing = nil
    }

    /// The rows on screen, top to bottom.
    var rows: [TodoTask] {
        let (today, history) = finished
        return showsHistory ? history : model.tasks.open + today + model.tasks.putOff
    }

    /// - Parameter field: the text view with the keyboard, if any.
    func handle(_ event: NSEvent, in field: NSTextView?) -> Bool {
        // An input method is still composing: every key is its own.
        if field?.hasMarkedText() == true { return false }
        guard let key = Self.key(for: event, vim: model.preferences.vimKeys) else { return false }
        return handle(key, fieldText: field?.string ?? "")
    }

    static func key(for event: NSEvent, vim: Bool) -> Key? {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        let code = Int(event.keyCode)
        let letter = event.charactersIgnoringModifiers?.lowercased()
        if flags == .command { return commandKey(code: code, letter: letter) }
        if vim, flags == .control { return letter == "j" ? .down : letter == "k" ? .up : nil }
        guard flags.isEmpty || flags == .shift else { return nil }
        // ⇧J and ⇧K reorder a selected row. With none selected they're typed.
        if vim, flags == .shift, letter == "j" { return .vimMoveDown }
        if vim, flags == .shift, letter == "k" { return .vimMoveUp }
        switch code {
        case kVK_UpArrow: return flags.isEmpty ? .up : nil
        case kVK_DownArrow: return flags.isEmpty ? .down : nil
        case kVK_Space: return .space
        case kVK_Return, kVK_ANSI_KeypadEnter: return .enter
        case kVK_Delete, kVK_ForwardDelete: return .delete
        case kVK_Escape: return .escape
        default: return .typing
        }
    }

    private static func commandKey(code: Int, letter: String?) -> Key? {
        switch code {
        case kVK_UpArrow: .moveUp
        case kVK_DownArrow: .moveDown
        case kVK_Return: .openLink
        default: letter == "z" ? .undo : letter == "v" ? .paste : letter == "," ? .settings : nil
        }
    }

    /// Returns `false` to let the key do what it normally would.
    func handle(_ key: Key, fieldText: String, pasteboard: NSPasteboard = .general) -> Bool {
        if key == .settings {
            model.showSettings()
            return true
        }
        if editing != nil {
            guard key == .escape else { return false }
            selected = editing
            editing = nil
            return true
        }
        switch key {
        case .undo:
            // With text in the field, ⌘Z is the text's own undo.
            guard fieldText.isEmpty, let restored = model.tasks.undoDelete() else { return false }
            if selected != nil { selected = restored }
            return true
        case .paste:
            let titles = TaskList.pastedTitles(pasteboard.string(forType: .string) ?? "")
            guard !titles.isEmpty else { return false }
            model.tasks.add(titles)
            showsHistory = false
            return true
        case .down, .up:
            return step(by: key == .down ? 1 : -1)
        case .typing:
            selected = nil
            return false
        case .escape where selected == nil && showsHistory:
            showsHistory = false
            return true
        default:
            guard let id = selected, let task = model.tasks.task(id) else { return false }
            return act(key, on: task)
        }
    }

    private func act(_ key: Key, on task: TodoTask) -> Bool {
        switch key {
        case .space: keepingPlace { model.tasks.toggle(task.id) }
        case .delete: keepingPlace { model.tasks.delete(task.id) }
        case .enter: if task.doneAt == nil { editing = task.id }
        case .escape: selected = nil
        case .moveUp, .vimMoveUp: move(task.id, by: -1)
        case .moveDown, .vimMoveDown: move(task.id, by: 1)
        case .openLink:
            if let link = task.links.first { NSWorkspace.shared.open(link.url) }
        default: return false
        }
        return true
    }

    /// ↓ from the field selects the first row, and ↑ from the first row goes back to it.
    private func step(by offset: Int) -> Bool {
        let ids = rows.map(\.id)
        guard let current = selected.flatMap(ids.firstIndex) else {
            guard offset > 0, let first = ids.first else { return false }
            selected = first
            return true
        }
        let next = current + offset
        selected = next < 0 ? nil : ids[min(next, ids.count - 1)]
        return true
    }

    /// Ticking or deleting moves the row, so select what takes its place.
    private func keepingPlace(_ change: () -> Void) {
        let index = rows.firstIndex { $0.id == selected } ?? 0
        change()
        let after = rows
        selected = after.isEmpty ? nil : after[min(index, after.count - 1)].id
    }

    func setPutOff(_ id: TodoTask.ID, _ putOff: Bool) {
        let change = { self.model.tasks.setPutOff(id, at: putOff ? .now : nil) }
        // A selected task that moves out of sight mustn't stay selected.
        if selected == id { keepingPlace(change) } else { change() }
    }

    /// A drag among the open tasks, the Tomorrow line and the tasks under it, counted in that order.
    func drag(from source: IndexSet, to destination: Int) {
        let count = model.tasks.open.count
        guard let from = source.first else { return }
        if from < count {
            model.tasks.move(from: source, to: min(destination, count))
        } else if from > count, destination <= count {
            model.tasks.bringBack(model.tasks.putOff[from - count - 1].id, at: destination)
        }
    }

    /// Reorders an open task by one place.
    func move(_ id: TodoTask.ID, by offset: Int) {
        let open = model.tasks.open
        guard let position = open.firstIndex(where: { $0.id == id }), open.indices.contains(position + offset) else { return }
        // `onMove` counts the destination before the row is taken out.
        model.tasks.move(from: [position], to: offset < 0 ? position - 1 : position + 2)
    }
}
