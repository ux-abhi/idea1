// © Pexilim
import BlinkKit
import Foundation

/// Tasks and notes of the notch edition, kept in one file on this Mac (ADR-0007: no server).
// shortcut: rewrites the whole file on every change, fine for thousands of items; move to SwiftData if notes grow large.
enum LocalItems {
    static let problem = "Couldn't save on this Mac. Check that your disk has space."

    static var file: URL { URL.applicationSupportDirectory.appending(path: "Blink/items.json") }

    static func load(from url: URL = file) -> [BlinkItem] {
        guard let data = try? Data(contentsOf: url) else { return [] } // first run: nothing saved yet
        do { return try JSONDecoder().decode([BlinkItem].self, from: data) } catch {
            // A damaged file is kept aside rather than overwritten by the next save.
            try? FileManager.default.moveItem(at: url, to: url.deletingPathExtension().appendingPathExtension("damaged-\(Int(Date.now.timeIntervalSince1970)).json"))
            return []
        }
    }

    static func save(_ items: [BlinkItem], to url: URL = file) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(items).write(to: url, options: [.atomic])
    }
}
