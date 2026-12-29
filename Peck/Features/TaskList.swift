import Foundation
import Observation

/// Every task, in the order shown. Saved after each change.
@Observable
final class TaskList {
    /// Finished tasks beyond this many are dropped, oldest first.
    static let finishedLimit = 500

    private(set) var all: [TodoTask] {
        didSet { if all != oldValue { store.save(all) } }
    }
    /// Deleted tasks and where they were, newest last. Kept until Peck quits.
    private(set) var deleted: [(task: TodoTask, index: Int)] = []
    @ObservationIgnored private let store: TaskStore

    init(store: TaskStore, now: Date = .now) {
        self.store = store
        var loaded = store.load()
        for index in loaded.indices where loaded[index].createdAt == nil && loaded[index].doneAt == nil {
            loaded[index].createdAt = now
        }
        all = loaded
        // Property observers don't run in `init`. Only save if something was stamped, so a file
        // that couldn't be read or moved aside is never overwritten.
        if loaded.contains(where: { $0.createdAt == now }) { store.save(loaded) }
    }

    /// What's left to do today.
    var open: [TodoTask] { all.filter { $0.doneAt == nil && $0.putOffAt == nil } }

    /// Put off until tomorrow.
    var putOff: [TodoTask] { all.filter { $0.doneAt == nil && $0.putOffAt != nil } }

    /// Newest first.
    var finished: [TodoTask] {
        all.filter { $0.doneAt != nil }.sorted { $0.doneAt ?? .distantPast > $1.doneAt ?? .distantPast }
    }

    func task(_ id: TodoTask.ID) -> TodoTask? { all.first { $0.id == id } }

    /// When the current day began: the last time the clock passed `hour`.
    nonisolated static func dayStart(for now: Date, hour: Int, calendar: Calendar = .current) -> Date {
        calendar.nextDate(
            after: now, matching: DateComponents(hour: hour, minute: 0, second: 0),
            matchingPolicy: .nextTime, direction: .backward) ?? calendar.startOfDay(for: now)
    }

    func add(_ title: String) {
        add([title])
    }

    func add(_ titles: [String]) {
        let new = titles.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map { TodoTask(title: $0, createdAt: .now) }
        if !new.isEmpty { all.append(contentsOf: new) }
    }

    /// The tasks in pasted text, one per line, without list markers. Empty for a single line,
    /// which is pasted as text.
    static func pastedTitles(_ text: String) -> [String] {
        let titles = text.components(separatedBy: .newlines)
            .map { $0.replacing(/^\s*(?:(?:[-*•]|\d+[.)])\s+)?(?:\[[ xX]?\]\s*)?/, with: "") }
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return titles.count > 1 ? titles : []
    }

    /// Puts an open task off until tomorrow, or with `nil` brings it back.
    func setPutOff(_ id: TodoTask.ID, at now: Date?) {
        guard let index = all.firstIndex(where: { $0.id == id }), all[index].doneAt == nil else { return }
        all[index].putOffAt = now
    }

    /// Brings back a task put off, placing it before the open task now at `position`.
    func bringBack(_ id: TodoTask.ID, at position: Int) {
        setPutOff(id, at: nil)
        guard let current = open.firstIndex(where: { $0.id == id }) else { return }
        move(from: [current], to: position < current ? position : position + 1)
    }

    /// Brings back tasks put off before today began.
    func returnPutOff(now: Date = .now, dayStartHour: Int, calendar: Calendar = .current) {
        let today = Self.dayStart(for: now, hour: dayStartHour, calendar: calendar)
        var returned = all
        for index in returned.indices where returned[index].putOffAt.map({ $0 < today }) == true {
            returned[index].putOffAt = nil
        }
        if returned != all { all = returned }
    }

    func setRepeat(_ id: TodoTask.ID, to repeats: Repeat?) {
        guard let index = all.firstIndex(where: { $0.id == id }) else { return }
        all[index].repeats = repeats
    }

    /// Adds a fresh copy of each finished repeating task that's due again. The finished one stays
    /// as history and stops repeating, so missed days don't pile up.
    func renewRepeating(now: Date = .now, dayStartHour: Int, calendar: Calendar = .current) {
        var renewed = all
        for index in all.indices {
            let task = all[index]
            guard let repeats = task.repeats, let doneAt = task.doneAt,
                  repeats.isDue(doneAt: doneAt, now: now, dayStartHour: dayStartHour, calendar: calendar) else { continue }
            renewed[index].repeats = nil
            renewed.append(TodoTask(title: task.title, createdAt: now, repeats: repeats))
        }
        if renewed != all { all = renewed }
    }

    func rename(_ id: TodoTask.ID, to title: String) {
        guard let index = all.firstIndex(where: { $0.id == id }) else { return }
        all[index].title = title
    }

    func toggle(_ id: TodoTask.ID, at now: Date = .now) {
        guard let index = all.firstIndex(where: { $0.id == id }) else { return }
        all[index].doneAt = all[index].doneAt == nil ? now : nil
        all[index].putOffAt = nil
        let extra = clearable.dropFirst(Self.finishedLimit).map(\.id)
        if !extra.isEmpty { all.removeAll { extra.contains($0.id) } }
    }

    func delete(_ id: TodoTask.ID) {
        guard let index = all.firstIndex(where: { $0.id == id }) else { return }
        if !all[index].title.trimmingCharacters(in: .whitespaces).isEmpty {
            deleted = Array((deleted + [(all[index], index)]).suffix(20))
        }
        all.remove(at: index)
    }

    /// Puts the last deleted task back. Returns it, or `nil` if there was none.
    @discardableResult
    func undoDelete() -> TodoTask.ID? {
        guard let (task, index) = deleted.popLast() else { return nil }
        all.insert(task, at: min(index, all.count))
        return task.id
    }

    /// Tasks whose text was erased.
    func removeEmpty() {
        all.removeAll { $0.title.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    /// Finished tasks that can go. One still waiting to repeat has to stay, or it never comes back.
    var clearable: [TodoTask] { finished.filter { $0.repeats == nil } }

    func clearFinished() {
        all.removeAll { $0.doneAt != nil && $0.repeats == nil }
    }

    /// Reorders open tasks; `source` and `destination` are positions among them, as `onMove` gives.
    func move(from source: IndexSet, to destination: Int) {
        var reordered = open
        let moved = source.map { reordered[$0] }
        let insertion = destination - source.count(in: 0..<destination)
        for index in source.reversed() { reordered.remove(at: index) }
        reordered.insert(contentsOf: moved, at: insertion)
        // Only the open tasks' own places change, so one put off keeps its place.
        var next = reordered.makeIterator()
        all = all.map { $0.doneAt == nil && $0.putOffAt == nil ? next.next() ?? $0 : $0 }
    }
}
