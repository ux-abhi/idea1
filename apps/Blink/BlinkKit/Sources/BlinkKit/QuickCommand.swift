// © Pexilim
import Foundation

/// Typed actions in the notch ("/task Pay rent friday 9am"): done at once on this device, no AI involved.
public enum QuickCommand: Equatable, Sendable {
    case task(title: String, due: Date?)
    case remind(title: String, due: Date?)
    case note(String)
    case timer(minutes: Double)
    case focus
    /// Spending in the owner's words ("8.50 lunch, 3 bus"); the AI sorts it into categories.
    case spent(String)
    /// Clears the conversation on this Mac (cards waiting for approval stay).
    case clear
    /// Opens the Google Meet invite card, filled with whatever was typed ("/meet Review sam@x.com fri 3pm").
    case meet(title: String, start: Date?, guests: [String])
    /// Meeting notes on this Mac: start ("take notes"), or stop and save them ("stop notes").
    case notes(stop: Bool)
    /// A card in a Space table: "Leads: Call Ana friday 3pm" (the table's name before a colon; without one, the app
    /// looks for a table whose name starts the text). `timed` when a time was given, not just a day.
    case card(table: String?, title: String, due: Date?, timed: Bool)

    /// Every command with an example, for the hint list.
    public static let all: [(name: String, example: String, about: String)] = [
        ("/task", "/task Send invoice friday 10am", "Add a task, with a date if you give one"),
        ("/remind", "/remind Call Sam tomorrow 4pm", "Add an Apple Reminder"),
        ("/note", "/note Idea for the website header", "Start a note"),
        ("/timer", "/timer 10", "Timer in minutes"),
        ("/focus", "/focus", "25-minute focus round"),
        ("/spent", "/spent 8.50 lunch, 3 bus", "Add what you spent; Blink sorts it"),
        ("/card", "/card Leads: Call Ana friday 3pm", "Add a card to a Space table"),
        ("/meet", "/meet Design review sam@example.com tomorrow 3pm", "Set up a Google Meet and invite people"),
        ("/notes", "/notes", "Take notes of this meeting (/notes stop saves them)"),
        ("/clear", "/clear", "Clear this chat"),
    ]

    /// The part of Blink a command belongs to, when it isn't for everyone (ADR-0006): /spent is Money, /card is Spaces,
    /// /notes is meeting recording.
    public static func feature(of name: String) -> Feature? {
        switch name { case "/spent": .money; case "/card": .spaces; case "/notes": .meetingRecording; default: nil }
    }

    /// Plain words for the same actions, no "/" needed: "remind me to call Sam at 4pm", "task send invoice friday",
    /// "note …", "timer 10 min", "focus", "spent 8.50 lunch", "meeting with sam@x.com tomorrow 3pm". Only clear openings
    /// count, so a question ("what's my next task?") still goes to the AI. Returns the "/" form, or nil.
    public static func slashForm(of text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.hasPrefix("/"), !trimmed.hasSuffix("?") else { return nil }
        let lower = trimmed.lowercased()
        // Longest openings first, so "remind me to" wins over "remind".
        let openings: [(String, String)] = [
            ("remind me to ", "/remind"), ("remind me about ", "/remind"), ("remind me ", "/remind"), ("reminder: ", "/remind"),
            ("reminder ", "/remind"), ("remind ", "/remind"),
            ("add a task to ", "/task"), ("add a task ", "/task"), ("add task ", "/task"), ("new task ", "/task"), ("task: ", "/task"),
            ("task ", "/task"), ("todo: ", "/task"), ("todo ", "/task"), ("to do: ", "/task"),
            ("note: ", "/note"), ("note ", "/note"), ("new note ", "/note"), ("jot down ", "/note"),
            ("set a timer for ", "/timer"), ("start a timer for ", "/timer"), ("timer for ", "/timer"), ("timer: ", "/timer"), ("timer ", "/timer"),
            ("add a card to ", "/card"), ("add card to ", "/card"), ("new card in ", "/card"), ("card: ", "/card"),
            ("spent ", "/spent"), ("i spent ", "/spent"), ("paid ", "/spent"),
            ("schedule a meeting ", "/meet"), ("set up a meeting ", "/meet"), ("meeting with ", "/meet"), ("meet with ", "/meet"), ("meet ", "/meet"),
        ]
        if ["focus", "start focus", "focus mode", "pomodoro"].contains(lower) { return "/focus" }
        let ending = lower.trimmingCharacters(in: CharacterSet(charactersIn: ".!"))
        if ["take notes", "take meeting notes", "start notes", "start taking notes", "take notes of this meeting"].contains(ending) {
            return "/notes"
        }
        if ["stop notes", "stop taking notes", "end notes", "stop meeting notes", "save notes"].contains(ending) { return "/notes stop" }
        guard let (opening, command) = openings.first(where: { lower.hasPrefix($0.0) }) else { return nil }
        let rest = String(trimmed.dropFirst(opening.count))
        // "meeting with Sam …" keeps "with Sam" in the title.
        return "\(command) " + (opening.hasPrefix("meeting with") || opening.hasPrefix("meet with") ? "with " + rest : rest)
    }

    /// The command for a finished line, or nil if it isn't one yet (still typing the name, or nothing after it).
    /// Plain words work too (see `slashForm`).
    /// `has` says which parts this person has; a command of a part they don't have isn't one.
    public static func parse(_ text: String, now: Date = .now, has: (Feature) -> Bool = { _ in true }) -> QuickCommand? {
        var trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let slash = slashForm(of: trimmed) { trimmed = slash }
        guard trimmed.hasPrefix("/") else { return nil }
        let name = trimmed.prefix { !$0.isWhitespace }.lowercased()
        if let feature = feature(of: name), !has(feature) { return nil }
        let rest = trimmed.dropFirst(name.count).trimmingCharacters(in: .whitespaces)
        switch name {
        case "/task", "/remind":
            guard !rest.isEmpty else { return nil }
            let parsed = TaskInput.parse(rest, now: now)
            guard !parsed.title.isEmpty else { return nil }
            return name == "/task" ? .task(title: parsed.title, due: parsed.due) : .remind(title: parsed.title, due: parsed.due)
        case "/note":
            return rest.isEmpty ? nil : .note(rest)
        case "/notes":
            return rest.isEmpty ? .notes(stop: false) : rest.lowercased() == "stop" ? .notes(stop: true) : nil
        case "/timer":
            // "10", "10m", "10 min", "1.5h", "1 hr"; anything else ("1h30") is refused rather than misread.
            guard let m = rest.lowercased().wholeMatch(of: /(\d{1,3}(?:\.\d+)?) ?(m|min|mins|minute|minutes|h|hr|hrs|hour|hours)?/),
                  let number = Double(m.1) else { return nil }
            let minutes = (m.2?.hasPrefix("h") ?? false) ? number * 60 : number
            return (1...480).contains(minutes) ? .timer(minutes: minutes) : nil
        case "/focus":
            return .focus
        case "/spent":
            return rest.contains(where: \.isNumber) ? .spent(rest) : nil
        case "/clear":
            return .clear
        case "/card":
            // The colon ends a word ("Leads: …"), so a time like "3:30" is never read as a table name.
            let colon = rest.firstMatch(of: /:(\s|$)/)?.range
            let named = colon.map { rest[..<$0.lowerBound].trimmingCharacters(in: .whitespaces) } ?? ""
            let table = named.isEmpty ? nil : named
            let text = table == nil ? rest : rest[colon!.upperBound...].trimmingCharacters(in: .whitespaces)
            let parsed = TaskInput.parse(text, now: now)
            guard !parsed.title.isEmpty else { return nil }
            // A day alone ("friday") comes back at noon; only a written time makes the card timed (and remind in the notch).
            let timed = parsed.due != nil && TaskInput.hasTime(text)
            return .card(table: table, title: parsed.title, due: parsed.due, timed: timed)
        case "/meet":
            // Emails are guests; a date is the start; what's left is the title.
            let guests = rest.split(whereSeparator: { $0.isWhitespace || $0 == "," })
                .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "<>;")) }
                .filter(isEmail)
            // Guests leave the title, and so does a "with"/"and" right before one ("with sam@x.com Launch" → "Launch").
            let all = rest.split(whereSeparator: \.isWhitespace)
            let isGuest = { (word: Substring) in guests.contains { word.contains($0) } }
            let words = all.indices.filter { i in
                !isGuest(all[i]) && !(["with", "and"].contains(all[i].lowercased()) && all.dropFirst(i + 1).first.map(isGuest) == true)
            }.map { all[$0] }
            let left = words.joined(separator: " ")
            let parsed = TaskInput.parse(left, now: now)
            // Only a time left ("tomorrow 3pm"): no title, so the invite card asks for one.
            var title = parsed.due != nil && parsed.title == left ? "" : parsed.title
            while let joiner = [" with", " and"].first(where: { title.lowercased().hasSuffix($0) }) { title = String(title.dropLast(joiner.count)) }
            return .meet(title: title.trimmingCharacters(in: .whitespaces), start: parsed.due, guests: guests.map { $0.lowercased() })
        default:
            return nil
        }
    }

    /// An address Google will take as a guest. Same rule as the server's (functions/google/input.ts EMAIL).
    public static func isEmail(_ text: String) -> Bool {
        text.wholeMatch(of: /[^\s@<>,;"]+@([A-Za-z0-9-]+\.)+[A-Za-z]{2,}/) != nil
    }

    /// Commands that start with what's typed so far ("/re" → /remind), while the name isn't finished.
    public static func suggestions(for text: String, has: (Feature) -> Bool = { _ in true }) -> [(name: String, example: String, about: String)] {
        let trimmed = text.trimmingCharacters(in: .whitespaces).lowercased()
        guard trimmed.hasPrefix("/"), !trimmed.contains(" ") else { return [] }
        return available(has).filter { $0.name.hasPrefix(trimmed) }
    }

    /// The commands this person has.
    public static func available(_ has: (Feature) -> Bool) -> [(name: String, example: String, about: String)] {
        all.filter { feature(of: $0.name).map(has) ?? true }
    }
}
