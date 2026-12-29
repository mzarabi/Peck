import Foundation
import Testing
@testable import Peck

private func temporaryStore() -> TaskStore {
    TaskStore(url: FileManager.default.temporaryDirectory.appending(path: "PeckTests-\(UUID().uuidString)/tasks.json"))
}

@MainActor
struct TaskListTests {
    @Test func addsTrimmedTasksAndSavesThem() {
        let store = temporaryStore()
        let list = TaskList(store: store)
        list.add("  water plants ")
        list.add("   ")
        #expect(TaskList(store: store).open.map(\.title) == ["water plants"])
    }

    @Test func tickingMovesToFinishedAndBack() throws {
        let list = TaskList(store: temporaryStore())
        list.add("a")
        let id = try #require(list.open.first?.id)
        list.toggle(id)
        #expect(list.open.isEmpty)
        #expect(list.finished.map(\.id) == [id])
        list.toggle(id)
        #expect(list.open.map(\.id) == [id])
    }

    @Test func reorderingKeepsFinishedTasks() throws {
        let list = TaskList(store: temporaryStore())
        for title in ["a", "b", "c", "d"] { list.add(title) }
        list.toggle(try #require(list.open.last?.id))
        list.move(from: [2], to: 0)
        #expect(list.open.map(\.title) == ["c", "a", "b"])
        list.move(from: [0], to: 3)
        #expect(list.open.map(\.title) == ["a", "b", "c"])
        #expect(list.finished.map(\.title) == ["d"])
    }

    @Test func erasedAndClearedTasksGo() throws {
        let list = TaskList(store: temporaryStore())
        list.add("a")
        list.add("b")
        list.rename(try #require(list.open.first?.id), to: " ")
        list.removeEmpty()
        list.toggle(try #require(list.open.first?.id))
        list.clearFinished()
        #expect(list.all.isEmpty)
    }

    @Test func anUnreadableFileIsKept() throws {
        let store = temporaryStore()
        let folder = store.url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: store.url)
        let list = TaskList(store: store)
        list.add("new")
        let kept = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasPrefix("tasks-unreadable") }
        #expect(kept.count == 1)
    }

    @Test func aDayStartsAtTheChosenHour() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        func date(_ day: Int, _ hour: Int) throws -> Date {
            try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour)))
        }
        #expect(TaskList.dayStart(for: try date(10, 2), hour: 4, calendar: calendar) == (try date(9, 4)))
        #expect(TaskList.dayStart(for: try date(10, 9), hour: 4, calendar: calendar) == (try date(10, 4)))
    }
}
