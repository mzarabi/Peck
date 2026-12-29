import Foundation
import os

/// The tasks as one JSON file, readable only by the user.
nonisolated struct TaskStore: Sendable {
    let url: URL

    static var standard: TaskStore {
        TaskStore(url: URL.applicationSupportDirectory.appending(path: "Peck/tasks.json"))
    }

    private var log: Logger { Logger(subsystem: "dev.zarabi.Peck", category: "Tasks") }

    /// A file that can't be read is moved aside, never overwritten.
    func load() -> [TodoTask] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        do {
            return try JSONDecoder().decode([TodoTask].self, from: Data(contentsOf: url))
        } catch {
            log.error("Couldn't read the tasks: \(error.localizedDescription)")
            let name = "tasks-unreadable-\(Int(Date.now.timeIntervalSince1970)).json"
            try? FileManager.default.moveItem(at: url, to: url.deletingLastPathComponent().appending(path: name))
            return []
        }
    }

    func save(_ tasks: [TodoTask]) {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(tasks).write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch {
            log.error("Couldn't save the tasks: \(error.localizedDescription)")
        }
    }
}
