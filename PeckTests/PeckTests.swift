import AppKit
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

private func utcCalendar() throws -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
    return calendar
}

/// March 2026: the 9th is a Monday.
private func march(_ day: Int, _ hour: Int = 12) throws -> Date {
    try #require(try utcCalendar().date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour)))
}

@MainActor
struct FeatureTests {
    @Test func aFileFromTheFirstReleaseStillOpens() throws {
        let store = temporaryStore()
        try FileManager.default.createDirectory(at: store.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let old = #"[{"id":"6F1A0C52-2B1E-4A3B-9C1D-0E5F6A7B8C9D","title":"open"},"#
            + #"{"id":"7F1A0C52-2B1E-4A3B-9C1D-0E5F6A7B8C9D","title":"done","doneAt":0}]"#
        try Data(old.utf8).write(to: store.url)
        let list = TaskList(store: store)
        #expect(list.all.map(\.title) == ["open", "done"])
        #expect(list.open.first?.createdAt != nil)
    }

    @Test func undoPutsADeletedTaskBackWhereItWas() throws {
        let list = TaskList(store: temporaryStore())
        list.add(["a", "b", "c"])
        list.delete(list.open[1].id)
        list.undoDelete()
        #expect(list.open.map(\.title) == ["a", "b", "c"])
        #expect(list.undoDelete() == nil)
    }

    @Test func aTaskPutOffComesBackNextDayInItsPlace() throws {
        let store = temporaryStore()
        let calendar = try utcCalendar()
        let list = TaskList(store: store)
        list.add(["a", "b", "c"])
        let b = list.open[1].id
        list.setPutOff(b, at: try march(9))
        #expect(list.open.map(\.title) == ["a", "c"])
        #expect(TaskList(store: store).putOff.map(\.id) == [b])
        list.move(from: [1], to: 0)
        list.returnPutOff(now: try march(10, 2), dayStartHour: 4, calendar: calendar)
        #expect(list.putOff.map(\.id) == [b])
        list.returnPutOff(now: try march(10, 5), dayStartHour: 4, calendar: calendar)
        #expect(list.open.map(\.title) == ["c", "b", "a"])
        list.setPutOff(b, at: try march(10))
        list.toggle(b)
        #expect(list.putOff.isEmpty)
        #expect(list.task(b)?.putOffAt == nil)
    }

    @Test func earlierDaysGoToHistory() throws {
        let defaults = try #require(UserDefaults(suiteName: "PeckTests-\(UUID().uuidString)"))
        let model = AppModel(store: temporaryStore(), preferences: Preferences(defaults: defaults))
        let state = PanelState(model: model)
        model.tasks.add(["old", "today", "open"])
        let ids = model.tasks.open.map(\.id)
        model.tasks.toggle(ids[0], at: .now.addingTimeInterval(-3 * 86_400))
        model.tasks.toggle(ids[1])
        #expect(state.rows.map(\.title) == ["open", "today"])
        state.toggleHistory()
        #expect(state.rows.map(\.title) == ["old"])
        #expect(state.handle(.escape, fieldText: ""))
        #expect(!state.showsHistory)
        state.toggleHistory()
        // It opens even with nothing in it.
        model.tasks.toggle(ids[0])
        #expect(state.showsHistory)
        #expect(state.rows.isEmpty)
    }

    @Test func pastedLinesBecomeTasks() {
        #expect(TaskList.pastedTitles("- milk\n\n* eggs\r\n2. bread\n- [ ] jam\n3.5 litres") == ["milk", "eggs", "bread", "jam", "3.5 litres"])
        #expect(TaskList.pastedTitles("just one line\n") == [])
    }

    @Test func repeatingTasksComeBackWhenDue() throws {
        let calendar = try utcCalendar()
        func due(_ rule: Repeat, done: Date, now: Date) -> Bool {
            rule.isDue(doneAt: done, now: now, dayStartHour: 4, calendar: calendar)
        }
        #expect(!due(.daily, done: try march(9), now: try march(10, 2)))
        #expect(due(.daily, done: try march(9), now: try march(10, 5)))
        #expect(!due(.weekdays, done: try march(13), now: try march(15)))
        #expect(due(.weekdays, done: try march(13), now: try march(16)))
        #expect(!due(.weekly(2), done: try march(10), now: try march(15)))
        #expect(due(.weekly(2), done: try march(10), now: try march(30)))
    }

    @Test func aRepeatingTaskIsCopiedOnceAndSurvivesClearing() throws {
        let list = TaskList(store: temporaryStore())
        list.add("water")
        let id = list.open[0].id
        list.setRepeat(id, to: .daily)
        list.toggle(id, at: try march(9))
        list.clearFinished()
        #expect(list.finished.count == 1)
        for _ in 0..<2 { list.renewRepeating(now: try march(12), dayStartHour: 4) }
        #expect(list.open.map(\.title) == ["water"])
        #expect(list.open.first?.repeats == .daily)
        #expect(list.finished.first?.repeats == nil)
    }

    @Test func ageCountsDaysNotHours() throws {
        let task = TodoTask(title: "a", createdAt: try march(9, 23))
        #expect(task.age(at: try march(10, 5), dayStartHour: 4, calendar: try utcCalendar()) == 1)
    }

    @Test func onlyWebAddressesBecomeLinks() {
        let task = TodoTask(title: "see https://example.com/a and mail a@example.com or file:///etc/hosts")
        #expect(task.links.map(\.url.absoluteString) == ["https://example.com/a"])
    }

    @Test func quietHoursCanCrossMidnight() throws {
        let preferences = Preferences(defaults: try #require(UserDefaults(suiteName: "PeckTests-\(UUID().uuidString)")))
        #expect(!preferences.isQuiet(atHour: 23))
        preferences.quietHours = true
        preferences.quietFrom = 22
        preferences.quietTo = 8
        #expect([21, 22, 3, 8].map { preferences.isQuiet(atHour: $0) } == [false, true, true, false])
    }

    @Test func pastingSeveralLinesAddsSeveralTasks() throws {
        let defaults = try #require(UserDefaults(suiteName: "PeckTests-\(UUID().uuidString)"))
        let model = AppModel(store: temporaryStore(), preferences: Preferences(defaults: defaults))
        let state = PanelState(model: model)
        let pasteboard = NSPasteboard.withUniqueName()
        pasteboard.setString("one line", forType: .string)
        #expect(!state.handle(.paste, fieldText: "", pasteboard: pasteboard))
        pasteboard.clearContents()
        pasteboard.setString("a\nb", forType: .string)
        #expect(state.handle(.paste, fieldText: "", pasteboard: pasteboard))
        #expect(model.tasks.open.map(\.title) == ["a", "b"])
    }

    @Test func draggingOutOfTomorrowBringsATaskBackWhereDropped() throws {
        let defaults = try #require(UserDefaults(suiteName: "PeckTests-\(UUID().uuidString)"))
        let model = AppModel(store: temporaryStore(), preferences: Preferences(defaults: defaults))
        let state = PanelState(model: model)
        model.tasks.add(["a", "b", "c", "d"])
        for task in model.tasks.open.suffix(2) { model.tasks.setPutOff(task.id, at: .now) }
        // Rows: a, b, the Tomorrow row, c, d.
        state.drag(from: [4], to: 1)
        #expect(model.tasks.open.map(\.title) == ["a", "d", "b"])
        // Rows: a, d, b, the Tomorrow row, c. Dropped just above the Tomorrow row.
        state.drag(from: [4], to: 3)
        #expect(model.tasks.open.map(\.title) == ["a", "d", "b", "c"])
        #expect(model.tasks.putOff.isEmpty)
    }

    @Test func vimKeysMoveWithControl() throws {
        let defaults = try #require(UserDefaults(suiteName: "PeckTests-\(UUID().uuidString)"))
        let model = AppModel(store: temporaryStore(), preferences: Preferences(defaults: defaults))
        let state = PanelState(model: model)
        model.tasks.add(["a", "b"])
        func press(_ letter: String, _ flags: NSEvent.ModifierFlags = []) throws -> Bool {
            let event = try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
                characters: letter, charactersIgnoringModifiers: letter, isARepeat: false, keyCode: 0x26))
            return state.handle(event, in: nil)
        }
        // Off unless asked for.
        #expect(!(try press("j", .control)))
        model.preferences.vimKeys = true
        #expect(!(try press("j")))
        #expect(try press("j", .control))
        #expect(try press("j", .control))
        #expect(state.selected == model.tasks.open[1].id)
        #expect(try press("k", .control))
        #expect(try press("k", .control))
        #expect(state.selected == nil)
        // Capitals are typed until a row is selected, then they reorder it.
        #expect(!(try press("J", .shift)))
        #expect(try press("j", .control))
        #expect(try press("J", .shift))
        #expect(model.tasks.open.map(\.title) == ["b", "a"])
        #expect(try press("K", .shift))
        #expect(model.tasks.open.map(\.title) == ["a", "b"])
    }

    @Test func theKeyboardSelectsTicksAndDeletes() throws {
        let defaults = try #require(UserDefaults(suiteName: "PeckTests-\(UUID().uuidString)"))
        let model = AppModel(store: temporaryStore(), preferences: Preferences(defaults: defaults))
        let state = PanelState(model: model)
        model.tasks.add(["a", "b", "c"])
        // Nothing selected: the keys belong to the text field.
        #expect(!state.handle(.space, fieldText: ""))
        #expect(state.handle(.down, fieldText: ""))
        #expect(state.handle(.space, fieldText: ""))
        #expect(model.tasks.open.map(\.title) == ["b", "c"])
        #expect(state.selected == model.tasks.open[0].id)
        #expect(state.handle(.delete, fieldText: ""))
        #expect(model.tasks.open.map(\.title) == ["c"])
        #expect(!state.handle(.undo, fieldText: "typed"))
        #expect(state.handle(.undo, fieldText: ""))
        #expect(model.tasks.open.map(\.title) == ["b", "c"])
        #expect(state.handle(.enter, fieldText: ""))
        #expect(!state.handle(.space, fieldText: "b"))
        #expect(state.handle(.escape, fieldText: "b"))
        #expect(state.editing == nil)
        #expect(state.handle(.up, fieldText: ""))
        #expect(state.selected == nil)
    }
}
