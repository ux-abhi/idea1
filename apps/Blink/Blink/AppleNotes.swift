// © Pexilim
#if os(macOS)
import AppKit
import BlinkKit

/// The notch edition keeps notes in Apple Notes, in a "Blink" folder, so they sync to the iPhone through iCloud and
/// survive a lost Mac. Apple has no API for Notes, so this is AppleScript (macOS asks once). Blink keeps a copy for
/// showing at once; Notes is the source of truth.
nonisolated enum AppleNotes {
    struct Note: Equatable, Sendable { let id: String; let modified: Date; let text: String }
    struct Problem: Error, Sendable { let notAllowed: Bool }

    static let folder = "Blink"
    /// One serial queue: NSAppleScript isn't thread-safe, and Notes can take seconds (never on the main thread).
    private static let queue = DispatchQueue(label: "blink.applenotes")

    /// Every note in the Blink folder (none when the folder isn't there yet).
    static func list() async throws -> [Note] {
        let unit = "character id 31", record = "character id 30"
        let output = try await run("""
            tell application id "com.apple.Notes"
                if not (exists folder "\(folder)") then return ""
                set out to ""
                repeat with n in notes of folder "\(folder)"
                    set out to out & (id of n) & \(unit) & ((modification date of n) as «class isot» as string) & \(unit) & (plaintext of n) & \(record)
                end repeat
                return out
            end tell
            """)
        return parse(output)
    }

    /// Makes the note; returns its Notes id.
    static func create(title: String, body: String) async throws -> String {
        try await run("""
            tell application id "com.apple.Notes"
                if not (exists folder "\(folder)") then make new folder with properties {name:"\(folder)"}
                set n to make new note at folder "\(folder)" with properties {body:"\(literal(html(title: title, body: body)))"}
                return id of n
            end tell
            """)
    }

    /// Writes the note; false when it's gone from Notes (deleted there).
    static func update(id: String, title: String, body: String) async throws -> Bool {
        try await run("""
            tell application id "com.apple.Notes"
                if not (exists note id "\(literal(id))") then return "gone"
                set body of note id "\(literal(id))" to "\(literal(html(title: title, body: body)))"
                return "ok"
            end tell
            """) == "ok"
    }

    /// Moves it to Notes' Recently Deleted, so it can still be brought back there.
    static func delete(id: String) async throws {
        _ = try await run("""
            tell application id "com.apple.Notes"
                if exists note id "\(literal(id))" then delete note id "\(literal(id))"
            end tell
            """)
    }

    // MARK: - Pure parts (tested)

    /// "id␟2026-12-18T17:00:00␟text␞…"
    static func parse(_ output: String) -> [Note] {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withFullDate, .withTime, .withColonSeparatorInTime, .withDashSeparatorInDate]
        iso.timeZone = .current // AppleScript's isot is local time
        return output.split(separator: "\u{1E}").compactMap { record in
            let parts = record.split(separator: "\u{1F}", maxSplits: 2, omittingEmptySubsequences: false)
            guard parts.count == 3, !parts[0].isEmpty else { return nil }
            return Note(id: String(parts[0]), modified: iso.date(from: String(parts[1])) ?? .distantPast, text: String(parts[2]))
        }
    }

    /// The title as the first line (Notes names the note after it), each line its own block, HTML-escaped.
    static func html(title: String, body: String) -> String {
        let escape = { (s: Substring) in
            s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
        }
        let lines = ([title] + body.split(separator: "\n", omittingEmptySubsequences: false).map(String.init))
        return lines.map { $0.isEmpty ? "<div><br></div>" : "<div>\(escape(Substring($0)))</div>" }.joined()
    }

    /// Title and body from a note's plain text: the first line, then the rest.
    static func split(_ text: String) -> (title: String, body: String) {
        let lines = text.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
        return (String(lines.first ?? "").trimmingCharacters(in: .whitespaces), lines.count > 1 ? String(lines[1]) : "")
    }

    /// Text inside an AppleScript string literal.
    static func literal(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }

    private static func run(_ source: String) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                var error: NSDictionary?
                let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
                if let error {
                    continuation.resume(throwing: Problem(notAllowed: (error[NSAppleScript.errorNumber] as? Int) == -1743))
                } else {
                    continuation.resume(returning: result?.stringValue ?? "")
                }
            }
        }
    }
}

/// How Blink's copy of the notes and the Blink folder in Notes come together after a read.
struct NotesMerge: Equatable {
    var notes: [BlinkItem]
    var links: [String: String]   // Blink note id → Notes id
    var toPush: [String]          // Blink note ids to write to Notes

    /// Changed last wins. A linked note gone from Notes was deleted there, so it goes here too; a note only in Notes
    /// is added; a Blink note never written to Notes is pushed.
    static func merge(local: [BlinkItem], links: [String: String], apple: [AppleNotes.Note], makeID: () -> String = { UUID().uuidString.lowercased() }) -> NotesMerge {
        let byID = Dictionary(apple.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var result = NotesMerge(notes: [], links: [:], toPush: [])
        for note in local {
            guard let appleID = links[note.id] else {
                result.notes.append(note)
                result.toPush.append(note.id)
                continue
            }
            guard let apple = byID[appleID] else { continue } // deleted in Notes
            result.links[note.id] = appleID
            if apple.modified > note.updatedAt.addingTimeInterval(1) {
                var changed = note
                (changed.title, changed.body) = AppleNotes.split(apple.text)
                changed.updatedAt = apple.modified
                result.notes.append(changed)
            } else {
                result.notes.append(note)
                if note.updatedAt > apple.modified.addingTimeInterval(1) { result.toPush.append(note.id) }
            }
        }
        let linked = Set(result.links.values)
        for apple in apple where !linked.contains(apple.id) {
            let (title, body) = AppleNotes.split(apple.text)
            let id = makeID()
            result.notes.append(BlinkItem(id: id, type: .note, title: title, body: body, updatedAt: apple.modified))
            result.links[id] = apple.id
        }
        return result
    }
}
#endif
