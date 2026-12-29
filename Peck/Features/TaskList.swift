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
    @ObservationIgnored private let store: TaskStore

    init(store: TaskStore) {
        self.store = store
        all = store.load()
    }

    var open: [TodoTask] { all.filter { $0.doneAt == nil } }

    /// Newest first.
    var finished: [TodoTask] {
        all.filter { $0.doneAt != nil }.sorted { $0.doneAt ?? .distantPast > $1.doneAt ?? .distantPast }
    }

    func task(_ id: TodoTask.ID) -> TodoTask? { all.first { $0.id == id } }

    /// When the current day began: the last time the clock passed `hour`.
    static func dayStart(for now: Date, hour: Int, calendar: Calendar = .current) -> Date {
        calendar.nextDate(
            after: now, matching: DateComponents(hour: hour, minute: 0, second: 0),
            matchingPolicy: .nextTime, direction: .backward) ?? calendar.startOfDay(for: now)
    }

    func add(_ title: String) {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        all.append(TodoTask(title: title))
    }

    func rename(_ id: TodoTask.ID, to title: String) {
        guard let index = all.firstIndex(where: { $0.id == id }) else { return }
        all[index].title = title
    }

    func toggle(_ id: TodoTask.ID, at now: Date = .now) {
        guard let index = all.firstIndex(where: { $0.id == id }) else { return }
        all[index].doneAt = all[index].doneAt == nil ? now : nil
        let extra = finished.dropFirst(Self.finishedLimit).map(\.id)
        if !extra.isEmpty { all.removeAll { extra.contains($0.id) } }
    }

    func delete(_ id: TodoTask.ID) {
        all.removeAll { $0.id == id }
    }

    /// Tasks whose text was erased.
    func removeEmpty() {
        all.removeAll { $0.title.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    func clearFinished() {
        all.removeAll { $0.doneAt != nil }
    }

    /// Reorders open tasks; `source` and `destination` are positions among them, as `onMove` gives.
    func move(from source: IndexSet, to destination: Int) {
        var reordered = open
        let moved = source.map { reordered[$0] }
        let insertion = destination - source.count(in: 0..<destination)
        for index in source.reversed() { reordered.remove(at: index) }
        reordered.insert(contentsOf: moved, at: insertion)
        all = reordered + all.filter { $0.doneAt != nil }
    }
}
