import Foundation

nonisolated struct TodoTask: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var title: String
    var doneAt: Date?
    // Added after 0.1.0, so optional: older files don't have them.
    var createdAt: Date?
    var repeats: Repeat?
    /// When it was put off. Hidden until the next day begins.
    var putOffAt: Date?

    /// Days boundaries crossed since the task was added.
    func age(at now: Date, dayStartHour: Int, calendar: Calendar = .current) -> Int {
        guard let createdAt else { return 0 }
        let first = TaskList.dayStart(for: createdAt, hour: dayStartHour, calendar: calendar)
        let today = TaskList.dayStart(for: now, hour: dayStartHour, calendar: calendar)
        return calendar.dateComponents([.day], from: first, to: today).day ?? 0
    }

    /// The web addresses in the title.
    var links: [(range: Range<String.Index>, url: URL)] {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return [] }
        return detector.matches(in: title, range: NSRange(title.startIndex..., in: title)).compactMap { match in
            guard let url = match.url, ["http", "https"].contains(url.scheme?.lowercased()),
                  let range = Range(match.range, in: title) else { return nil }
            return (range, url)
        }
    }
}

/// When a finished task comes back.
nonisolated enum Repeat: Codable, Equatable, Hashable, Sendable {
    case daily
    case weekdays
    /// `Calendar`'s numbering: 1 is Sunday.
    case weekly(Int)

    func occurs(on day: Date, calendar: Calendar) -> Bool {
        switch self {
        case .daily: true
        case .weekdays: !calendar.isDateInWeekend(day)
        case .weekly(let weekday): calendar.component(.weekday, from: day) == weekday
        }
    }

    /// Whether a day it falls on has begun since it was finished.
    func isDue(doneAt: Date, now: Date, dayStartHour: Int, calendar: Calendar = .current) -> Bool {
        var day = TaskList.dayStart(for: doneAt, hour: dayStartHour, calendar: calendar)
        let today = TaskList.dayStart(for: now, hour: dayStartHour, calendar: calendar)
        // Any rule comes round within a week.
        for _ in 0..<7 {
            guard let next = calendar.date(byAdding: .day, value: 1, to: day), next <= today else { return false }
            if occurs(on: next, calendar: calendar) { return true }
            day = next
        }
        return false
    }
}
