// © Pexilim
import BlinkKit
import Foundation

/// The notch edition keeps its things in JSON files on this Mac (ADR-0007: no server for data).
// shortcut: rewrites the whole file on every change, fine for thousands of items; move to SwiftData if notes grow large.
enum LocalFile {
    static let problem = "Couldn't save on this Mac. Check that your disk has space."

    static func url(_ name: String) -> URL { URL.applicationSupportDirectory.appending(path: "Blink/\(name)") }

    /// nil on first run (nothing saved yet) or when the file is damaged; a damaged file is kept aside, never overwritten.
    static func load<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        do { return try JSONDecoder().decode(type, from: data) } catch {
            try? FileManager.default.moveItem(at: url, to: url.deletingPathExtension().appendingPathExtension("damaged-\(Int(Date.now.timeIntervalSince1970)).json"))
            return nil
        }
    }

    static func save<T: Encodable>(_ value: T, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: url, options: [.atomic])
    }
}

/// Tasks and notes.
enum LocalItems {
    static let problem = LocalFile.problem
    static var file: URL { LocalFile.url("items.json") }
    static func load(from url: URL = file) -> [BlinkItem] { LocalFile.load([BlinkItem].self, from: url) ?? [] }
    static func save(_ items: [BlinkItem], to url: URL = file) throws { try LocalFile.save(items, to: url) }
}

/// Habits and their answers (habit id → day → answer).
struct LocalHabits: Codable, Equatable {
    var habits: [Habit] = []
    var answers: [String: [String: HabitAnswer]] = [:]

    static var file: URL { LocalFile.url("habits.json") }
    static func load(from url: URL = file) -> LocalHabits { LocalFile.load(LocalHabits.self, from: url) ?? LocalHabits() }
    func save(to url: URL = Self.file) throws { try LocalFile.save(self, to: url) }
}
