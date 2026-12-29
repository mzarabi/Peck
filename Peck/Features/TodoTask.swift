import Foundation

nonisolated struct TodoTask: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var title: String
    var doneAt: Date?
}
