// © Pexilim
import Foundation

/// A table block's column (a property, in Notion's words): a name, what kind of value it holds, and for a Category its
/// options.
public struct SpaceColumn: Codable, Equatable, Hashable, Identifiable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case text, number, category, tags, checkbox, date, email, phone, link, person, file
        public var title: String {
            switch self {
            case .text: "Text"
            case .number: "Number"
            case .phone: "Phone"
            case .person: "Person"
            case .category: "Category"
            case .tags: "Tags"
            case .checkbox: "Checkbox"
            case .date: "Date"
            case .email: "Email"
            case .link: "URL"
            case .file: "File"
            }
        }
    }
    public let id: String
    public var name: String
    public var kind: Kind
    /// A Category's choices, in order (cells hold the option's id, so renaming an option changes every card at once).
    public var options: [SpaceOption]?
    /// How wide the column is drawn in a table, in points; nil is the standard width.
    public var width: Double?

    public static let widths: [(name: String, value: Double)] = [("Narrow", 120), ("Medium", 180), ("Wide", 280), ("Extra Wide", 400)]

    public init(id: String = String(UUID().uuidString.lowercased().prefix(8)), name: String, kind: Kind = .text, options: [SpaceOption]? = nil) {
        (self.id, self.name, self.kind, self.options) = (id, name, kind, options)
    }
}

/// One choice of a Category column, with an Apple system colour by name.
public struct SpaceOption: Codable, Equatable, Hashable, Identifiable, Sendable {
    public static let colors = ["gray", "brown", "red", "orange", "yellow", "green", "mint", "teal", "cyan", "blue", "indigo", "purple", "pink"]
    public let id: String
    public var name: String
    public var color: String

    public init(id: String = String(UUID().uuidString.lowercased().prefix(8)), name: String, color: String) {
        (self.id, self.name, self.color) = (id, name, color)
    }
}

/// A saved way of looking at a table: as rows or as a board grouped by a Category, with its own filters and sort.
public struct SpaceTableView: Codable, Equatable, Hashable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable { case table, board, calendar }
    public let id: String
    public var name: String
    public var kind: Kind
    /// The Category column a board is grouped by; for a calendar, the Date column it places cards by.
    public var groupBy: String?
    public var filters: [RowFilter]
    public var sortColumn: String?
    public var sortAscending: Bool
    /// Columns this view doesn't show (they're still there, and still in other views and on the card).
    public var hidden: [String]?
    /// Board look: card size ("small", "medium", "large"), coloured columns, notes on cards, empty columns, and the
    /// board columns (options) this view hides. Nil means the default.
    public var cardSize: String?
    public var colorColumns: Bool?
    public var showNotes: Bool?
    public var hideEmpty: Bool?
    public var hiddenGroups: [String]?

    public init(id: String = String(UUID().uuidString.lowercased().prefix(8)), name: String, kind: Kind, groupBy: String? = nil,
                filters: [RowFilter] = [], sortColumn: String? = nil, sortAscending: Bool = true) {
        (self.id, self.name, self.kind, self.groupBy) = (id, name, kind, groupBy)
        (self.filters, self.sortColumn, self.sortAscending) = (filters, sortColumn, sortAscending)
    }
}

/// One filter: a column, how to compare, and the value ("is Ready", "contains Berlin", "is checked").
public struct RowFilter: Codable, Equatable, Hashable, Identifiable, Sendable {
    public enum Op: String, Codable, CaseIterable, Sendable {
        case contains, is_, isNot, isEmpty, isNotEmpty, checked, unchecked
        public var title: String {
            switch self {
            case .contains: "contains"
            case .is_: "is"
            case .isNot: "is not"
            case .isEmpty: "is empty"
            case .isNotEmpty: "is not empty"
            case .checked: "is checked"
            case .unchecked: "is not checked"
            }
        }
        /// The comparisons that make sense for a kind of column.
        public static func choices(for kind: SpaceColumn.Kind) -> [Op] {
            switch kind {
            case .checkbox: [.checked, .unchecked]
            case .category: [.is_, .isNot, .isEmpty, .isNotEmpty]
            default: [.contains, .is_, .isEmpty, .isNotEmpty]
            }
        }
        public var needsValue: Bool { ![.isEmpty, .isNotEmpty, .checked, .unchecked].contains(self) }
    }
    public let id: String
    public var column: String
    public var op: Op
    public var value: String

    public init(id: String = String(UUID().uuidString.lowercased().prefix(8)), column: String, op: Op, value: String = "") {
        (self.id, self.column, self.op, self.value) = (id, column, op, value)
    }
}

/// One row of a table block: column id → text.
public struct SpaceRow: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let blockID: String
    public var position: Double
    public var cells: [String: String]

    enum CodingKeys: String, CodingKey { case id, position, cells; case blockID = "block_id" }

    public init(id: String = UUID().uuidString.lowercased(), blockID: String, position: Double, cells: [String: String] = [:]) {
        (self.id, self.blockID, self.position, self.cells) = (id, blockID, position, cells)
    }
}

/// Tables in Spaces: reading a CSV into one, writing one out, and turning its rows into bulk mail contacts.
public enum SpaceTable {
    public static let rowLimit = 2000, columnLimit = 30, cellLimit = 1000, noteLimit = 3000 // a post can be 3,000 characters (ADR-0004 §7); a row is capped at 8 KB on the server, with all its cells
    /// The cell that holds a card's own note (not a column, so it never shows as one).
    public static let noteKey = "_note"
    /// A note cut to fit the card: at most `noteLimit` characters, and the whole row within the server's 8 KB (Hindi and
    /// emoji take 3–4 bytes a character, so a long note in them is cut sooner).
    public static func fitNote(_ note: String, with cells: [String: String]) -> String {
        var text = String(note.prefix(noteLimit))
        let fits = { (t: String) in (try? JSONEncoder().encode(cells.merging([noteKey: t]) { $1 }).count).map { $0 <= 7600 } ?? false }
        while !text.isEmpty, !fits(text) { text = String(text.prefix(text.count * 9 / 10)) }
        return text
    }

    /// The cell that makes a card repeat (a habit, a weekly review): ticking it off moves its date on instead.
    public static let repeatKey = "_repeat"

    public enum Repeat: String, CaseIterable, Sendable {
        case daily, weekdays, weekly
        public var title: String {
            switch self {
            case .daily: "Every Day"
            case .weekdays: "Every Weekday"
            case .weekly: "Every Week"
            }
        }
    }

    /// A repeating card's next Date cell after it's done on `now`: the first time after today, same time of day, so
    /// missed days don't pile up. Nil when the cell isn't a date.
    public static func next(after raw: String, repeat rule: Repeat, now: Date = .now, calendar: Calendar = .current) -> String? {
        guard var (date, timed) = when(raw, calendar: calendar) else { return nil }
        let today = calendar.startOfDay(for: now)
        repeat {
            date = calendar.date(byAdding: .day, value: rule == .weekly ? 7 : 1, to: date) ?? date
            while rule == .weekdays, calendar.isDateInWeekend(date) { date = calendar.date(byAdding: .day, value: 1, to: date) ?? date }
        } while calendar.startOfDay(for: date) <= today
        return dateCell(date, timed: timed, calendar: calendar)
    }

    /// A CSV (or tab-separated text) with a header row as columns and rows; column kinds guessed from names and values.
    public static func fromCSV(_ text: String) -> (columns: [SpaceColumn], rows: [[String: String]]) {
        let lines = text.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard let header = lines.first else { return ([], []) }
        let separator: Character = header.contains("\t") ? "\t" : header.filter { $0 == ";" }.count > header.filter { $0 == "," }.count ? ";" : ","
        let names = ContactList.cells(header, separator).prefix(columnLimit)
        let values = lines.dropFirst().prefix(rowLimit).map { ContactList.cells($0, separator) }
        let columns = names.enumerated().map { i, name in
            let sample = values.compactMap { i < $0.count ? $0[i] : nil }.filter { !$0.isEmpty }.prefix(20)
            let lower = name.lowercased()
            let kind: SpaceColumn.Kind =
                lower.contains("mail") || (!sample.isEmpty && sample.allSatisfy(ContactList.isAddress)) ? .email
                : ["phone", "mobile"].contains(where: lower.contains) || lower == "tel" ? .phone
                : lower.contains("tag") ? .tags
                : ["website", "url", "link", "site"].contains(where: lower.contains) || (!sample.isEmpty && sample.allSatisfy { $0.lowercased().hasPrefix("http") }) ? .link
                : !sample.isEmpty && sample.allSatisfy({ number($0) != nil }) ? .number
                : .text
            return SpaceColumn(name: name.isEmpty ? "Column \(i + 1)" : String(name.prefix(60)), kind: kind)
        }
        let rows = values.map { cells in
            Dictionary(uniqueKeysWithValues: zip(columns, cells).filter { !$0.1.isEmpty }.map { ($0.0.id, String($0.1.prefix(cellLimit))) })
        }
        return (columns, rows)
    }

    /// A column given a new type, and the rows whose cells must change with it. A Category cell holds an option's id,
    /// so leaving Category writes the option's name into each cell (else Text would show "a1b2c3d4"), and becoming a
    /// Category turns the distinct values into options (up to 30), so nothing typed is lost.
    public static func converting(_ column: SpaceColumn, to kind: SpaceColumn.Kind, rows: [SpaceRow]) -> (column: SpaceColumn, rows: [SpaceRow], dropped: Int) {
        var changed = column
        changed.kind = kind
        guard column.kind != kind else { return (changed, [], 0) }
        var rewrite: (String) -> String? = { _ in nil }
        var dropped = 0
        if column.kind == .category {
            let names = Dictionary((column.options ?? []).map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
            rewrite = { names[$0] }
        } else if kind == .category {
            var options = column.options ?? []
            var extra = Set<String>()
            for row in rows {
                let value = String((row.cells[column.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
                guard !value.isEmpty, !options.contains(where: { $0.name == value }) else { continue }
                // shortcut: 30 options at most (a longer list isn't a category); the rest keep their text, which a
                // Category can't show, and the caller says how many. Raise it if real tables need more.
                guard options.count < 30 else { extra.insert(value); continue }
                options.append(SpaceOption(name: String(value.prefix(60)), color: SpaceOption.colors[options.count % SpaceOption.colors.count]))
            }
            changed.options = options
            dropped = extra.count
            let ids = Dictionary(options.map { ($0.name, $0.id) }, uniquingKeysWith: { a, _ in a })
            rewrite = { ids[String($0.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))] }
        } else {
            return (changed, [], 0)
        }
        let rows = rows.compactMap { row -> SpaceRow? in
            guard let raw = row.cells[column.id], !raw.isEmpty, let new = rewrite(raw), new != raw else { return nil }
            var row = row
            row.cells[column.id] = new
            return row
        }
        return (changed, rows, dropped)
    }

    /// A Number cell's value: "1250", "-3.5", or as typed in this Mac's language ("1.250,5" in German); nil when it isn't a number.
    public static func number(_ raw: String) -> Double? {
        let text = raw.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }
        if let plain = Double(text), plain.isFinite { return plain }
        // NumberFormatter reads the whole text or nothing ("12 apples" isn't a number), in this Mac's language.
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        return formatter.number(from: text).map(\.doubleValue).flatMap { $0.isFinite ? $0 : nil }
    }

    /// A phone number: digits with an optional leading +, spaces, dashes, dots and brackets; at least 5 digits.
    public static func isPhone(_ raw: String) -> Bool {
        raw.filter(\.isNumber).count >= 5 && raw.allSatisfy { $0.isNumber || " +-().".contains($0) }
            && !raw.dropFirst().contains("+")
    }

    /// What a cell shows: a Category's option name, "Yes" for a ticked checkbox, else the text.
    public static func display(_ row: SpaceRow, _ column: SpaceColumn) -> String {
        let raw = row.cells[column.id] ?? ""
        switch column.kind {
        // By name too: a type change that saved the cells but not the column leaves names in a Category's cells.
        case .category: return column.options?.first { $0.id == raw || $0.name == raw }?.name ?? ""
        case .checkbox: return raw == "true" ? "Yes" : ""
        case .file: return fileParts(raw)?.name ?? ""
        default: return raw
        }
    }

    /// A File cell holds "path|name": where the file lives in the owner's folder, and what it was called.
    public static func fileCell(path: String, name: String) -> String {
        "\(path)|\(name.replacingOccurrences(of: "|", with: " ").prefix(200))"
    }

    public static func fileParts(_ raw: String) -> (path: String, name: String)? {
        guard let bar = raw.firstIndex(of: "|") else { return nil }
        let path = String(raw[..<bar]), name = String(raw[raw.index(after: bar)...])
        guard !path.isEmpty, !path.contains(".."), !name.isEmpty else { return nil }
        return (path, name)
    }

    /// The days a month calendar shows: whole weeks, from the week the month starts in to the week it ends in.
    public static func monthDays(containing day: Date, calendar: Calendar = .current) -> [Date] {
        guard let month = calendar.dateInterval(of: .month, for: day),
              let first = calendar.dateInterval(of: .weekOfMonth, for: month.start)?.start,
              let last = calendar.dateInterval(of: .weekOfMonth, for: month.end.addingTimeInterval(-1))?.end else { return [] }
        var days: [Date] = [], current = first
        while current < last, days.count < 42 {
            days.append(current)
            guard let next = calendar.date(byAdding: .day, value: 1, to: current) else { break }
            current = next
        }
        return days
    }

    /// Rows by the day in a Date column ("2026-11-24", or "2026-11-24 15:00" with a time), keeping their order; rows
    /// with no date are left out.
    public static func byDay(_ rows: [SpaceRow], column: String) -> [String: [SpaceRow]] {
        Dictionary(grouping: rows.filter { when($0.cells[column] ?? "") != nil }) { String($0.cells[column]!.prefix(10)) }
    }

    /// A Date cell as a moment: "2026-11-24" is that day (no time), "2026-11-24 15:00" is that day at 15:00.
    public static func when(_ raw: String, calendar: Calendar = .current) -> (date: Date, timed: Bool)? {
        guard let day = HabitDay.date(fromKey: String(raw.prefix(10)), calendar: calendar) else { return nil }
        if raw.count == 10 { return (day, false) }
        let time = raw.dropFirst(11).split(separator: ":").compactMap { Int($0) }
        guard raw.count == 16, time.count == 2, (0..<24).contains(time[0]), (0..<60).contains(time[1]),
              let at = calendar.date(bySettingHour: time[0], minute: time[1], second: 0, of: day) else { return nil }
        return (at, true)
    }

    /// The Date cell for a moment: with its time when `timed`.
    public static func dateCell(_ date: Date, timed: Bool, calendar: Calendar = .current) -> String {
        let day = HabitDay.key(date, calendar: calendar)
        guard timed else { return day }
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return day + String(format: " %02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    /// A card is done when a Category says "Done" or a checkbox called "Done" is ticked.
    public static func isDone(_ row: SpaceRow, columns: [SpaceColumn]) -> Bool {
        columns.contains { column in
            switch column.kind {
            case .category: column.options?.first { $0.id == row.cells[column.id] }?.name.caseInsensitiveCompare("Done") == .orderedSame
            case .checkbox: column.name.caseInsensitiveCompare("Done") == .orderedSame && row.cells[column.id] == "true"
            default: false
            }
        }
    }

    /// "Spread over the week": cards not done and without a date get one of the next five working days (today
    /// first, when it's a weekday), each on the day with the fewest cards so far, in the table's order. Returns the
    /// changed rows; empty when there's no Date property or nothing to place.
    public static func spread(_ rows: [SpaceRow], columns: [SpaceColumn], from now: Date = .now, calendar: Calendar = .current) -> [SpaceRow] {
        guard let date = columns.first(where: { $0.kind == .date }) else { return [] }
        var days: [Date] = []
        var day = calendar.startOfDay(for: now)
        while days.count < 5 {
            if !calendar.isDateInWeekend(day) { days.append(day) }
            day = calendar.date(byAdding: .day, value: 1, to: day)!
        }
        let keys = days.map { HabitDay.key($0, calendar: calendar) }
        var load = Dictionary(uniqueKeysWithValues: keys.map { ($0, 0) })
        for row in rows where !isDone(row, columns: columns) {
            if let key = row.cells[date.id].map({ String($0.prefix(10)) }), load[key] != nil { load[key]! += 1 }
        }
        return rows.filter { ($0.cells[date.id] ?? "").isEmpty && !isDone($0, columns: columns) }.map { row in
            let key = keys.min { load[$0]! < load[$1]! }! // ties go to the earlier day
            load[key]! += 1
            var changed = row
            changed.cells[date.id] = key
            return changed
        }
    }

    /// The change that ticks a card off: its Category's "Done" option, else its "Done" checkbox; nil when it has neither.
    public static func doneCell(columns: [SpaceColumn]) -> (column: String, value: String)? {
        for column in columns where column.kind == .category {
            if let done = column.options?.first(where: { $0.name.caseInsensitiveCompare("Done") == .orderedSame }) { return (column.id, done.id) }
        }
        return columns.first { $0.kind == .checkbox && $0.name.caseInsensitiveCompare("Done") == .orderedSame }.map { ($0.id, "true") }
    }

    /// Cards that aren't done yet and have a date in the table's first Date property: the ones Today and the notch
    /// bring back.
    public static func datedCards(_ table: SpaceBlock, rows: [SpaceRow], calendar: Calendar = .current) -> [DatedCard] {
        let columns = table.data.columns ?? []
        guard let date = columns.first(where: { $0.kind == .date }) else { return [] }
        let title = columns.first { $0.kind == .text }
        return rows.compactMap { row in
            guard let at = when(row.cells[date.id] ?? "", calendar: calendar), !isDone(row, columns: columns) else { return nil }
            let name = title.map { display(row, $0) }.flatMap { $0.isEmpty ? nil : $0 } ?? "Untitled"
            return DatedCard(rowID: row.id, blockID: table.id, spaceID: table.spaceID, title: name, due: at.date, timed: at.timed)
        }
    }

    /// The rows a view shows: its filters (all must match) and a search over every cell, in its sort order (else as
    /// they were added).
    public static func apply(_ view: SpaceTableView, columns: [SpaceColumn], rows: [SpaceRow], search: String = "") -> [SpaceRow] {
        let byID = Dictionary(uniqueKeysWithValues: columns.map { ($0.id, $0) })
        let query = search.trimmingCharacters(in: .whitespaces)
        var shown = rows.filter { row in
            view.filters.allSatisfy { filter in
                guard let column = byID[filter.column] else { return true } // a filter on a deleted column hides nothing
                let raw = row.cells[column.id] ?? "", text = display(row, column)
                switch filter.op {
                case .contains: return filter.value.isEmpty || text.localizedCaseInsensitiveContains(filter.value)
                case .is_: return column.kind == .category ? raw == filter.value : text.caseInsensitiveCompare(filter.value) == .orderedSame
                case .isNot: return column.kind == .category ? raw != filter.value : text.caseInsensitiveCompare(filter.value) != .orderedSame
                case .isEmpty: return text.isEmpty
                case .isNotEmpty: return !text.isEmpty
                case .checked: return raw == "true"
                case .unchecked: return raw != "true"
                }
            } && (query.isEmpty || columns.contains { display(row, $0).localizedCaseInsensitiveContains(query) }
                  || (row.cells[noteKey] ?? "").localizedCaseInsensitiveContains(query))
        }
        if let id = view.sortColumn, let column = byID[id] {
            // Category sorts by its options' order; empty cells always last.
            let rank = { (row: SpaceRow) -> String in
                if column.kind == .category, let i = column.options?.firstIndex(where: { $0.id == row.cells[id] }) { return String(format: "%04d", i) }
                return display(row, column).lowercased()
            }
            shown.sort { a, b in
                if column.kind == .number, let x = number(a.cells[id] ?? ""), let y = number(b.cells[id] ?? "") {
                    return view.sortAscending ? x < y : x > y
                }
                let (x, y) = (rank(a), rank(b))
                if x.isEmpty != y.isEmpty { return !x.isEmpty }
                return view.sortAscending ? x < y : x > y
            }
        }
        return shown
    }

    /// A board's columns: one per option of the Category, in order, then the cards with none.
    public static func groups(_ rows: [SpaceRow], by column: SpaceColumn) -> [(option: SpaceOption?, rows: [SpaceRow])] {
        let options = column.options ?? []
        let known = Set(options.map(\.id))
        return options.map { option in (option, rows.filter { $0.cells[column.id] == option.id }) }
            + [(nil, rows.filter { !known.contains($0.cells[column.id] ?? "") })]
    }

    /// The table as CSV, header first, quoted where needed.
    public static func csv(columns: [SpaceColumn], rows: [SpaceRow]) -> String {
        func quote(_ s: String) -> String { s.contains(where: { ",\"\n".contains($0) }) ? "\"\(s.replacingOccurrences(of: "\"", with: "\"\""))\"" : s }
        return ([columns.map { quote($0.name) }.joined(separator: ",")]
                + rows.map { row in columns.map { quote(display(row, $0)) }.joined(separator: ",") }).joined(separator: "\n")
    }

    /// The column with the addresses: one typed Email, else the column where most filled cells are addresses (a list
    /// pasted into Text columns still works).
    public static func emailColumn(columns: [SpaceColumn], rows: [SpaceRow]) -> SpaceColumn? {
        if let typed = columns.first(where: { $0.kind == .email }) { return typed }
        return columns.first { column in
            let filled = rows.compactMap { $0.cells[column.id] }.filter { !$0.isEmpty }
            return !filled.isEmpty && filled.filter { ContactList.isAddress($0.trimmingCharacters(in: .whitespaces).lowercased()) }.count * 2 > filled.count
        }
    }

    /// A tags cell as tags: "#warm, studio" → ["warm", "studio"].
    public static func tags(in cell: String) -> [String] {
        cell.components(separatedBy: CharacterSet(charactersIn: ", ")).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "# ")).lowercased() }.filter { !$0.isEmpty }
    }

    /// Every tag used in the table's tag columns, sorted.
    public static func allTags(columns: [SpaceColumn], rows: [SpaceRow]) -> [String] {
        let tagColumns = columns.filter { $0.kind == .tags }.map(\.id)
        return Set(rows.flatMap { row in tagColumns.flatMap { tags(in: row.cells[$0] ?? "") } }).sorted()
    }

    /// The rows (with `tag`, or all when it's empty) as bulk mail contacts: the first email column is the address, a
    /// "name" (or first + last name) column the name, every other filled cell a field the mail may use.
    public static func contacts(columns: [SpaceColumn], rows: [SpaceRow], tag: String) -> (contacts: [(rowID: String, contact: ContactList.Contact)], problems: [String]) {
        guard let email = emailColumn(columns: columns, rows: rows) else {
            return ([], ["No column in this table holds email addresses. Add one, or set a column's type to Email."])
        }
        let wanted = tags(in: tag).first
        let tagColumns = columns.filter { $0.kind == .tags }.map(\.id)
        let lower = { (c: SpaceColumn) in c.name.lowercased() }
        var found: [(String, ContactList.Contact)] = [], problems: [String] = [], seen: Set<String> = []
        for (index, row) in rows.enumerated() {
            if let wanted, !tagColumns.contains(where: { tags(in: row.cells[$0] ?? "").contains(wanted) }) { continue }
            let address = (row.cells[email.id] ?? "").trimmingCharacters(in: .whitespaces).lowercased()
            guard ContactList.isAddress(address) else {
                problems.append("Row \(index + 1): “\(address.isEmpty ? "no email" : address)” isn't an email address."); continue
            }
            guard seen.insert(address).inserted else { problems.append("Row \(index + 1): \(address) is already in the list."); continue }
            let full = columns.first { ["name", "full name"].contains(lower($0)) }.flatMap { row.cells[$0.id] }
            let first = columns.first { ["first name", "firstname"].contains(lower($0)) }.flatMap { row.cells[$0.id] }
            let last = columns.first { ["last name", "lastname", "surname"].contains(lower($0)) }.flatMap { row.cells[$0.id] }
            let name = full ?? [first, last].compactMap { $0 }.joined(separator: " ")
            let used = Set([email.id] + columns.filter { ["name", "full name", "first name", "firstname", "last name", "lastname", "surname"].contains(lower($0)) }.map(\.id))
            var fields: [String: String] = [:]
            for column in columns where !used.contains(column.id) {
                let value = display(row, column)
                if !value.isEmpty { fields[lower(column)] = String(value.prefix(500)) }
            }
            found.append((row.id, ContactList.Contact(email: address, name: String(name.prefix(200)), fields: fields)))
        }
        return (found, problems)
    }
}


/// A change to a table the AI proposed ("make this a content calendar"); shown to the owner, applied only on Apply.
public struct TablePlan: Decodable, Equatable, Sendable {
    public struct NewColumn: Decodable, Equatable, Sendable { public let name: String; public let kind: String; public let options: [String] }
    public struct NewOptions: Decodable, Equatable, Sendable { public let column: String; public let options: [String] }
    public struct Rename: Decodable, Equatable, Sendable { public let from: String; public let to: String }
    public struct Filter: Decodable, Equatable, Sendable { public let column: String; public let op: String; public let value: String }
    public struct View: Decodable, Equatable, Sendable {
        public let kind: String; public let name: String; public let groupBy: String?
        public let filters: [Filter]; public let sortColumn: String?; public let sortAscending: Bool
    }
    public let summary: String
    public let addColumns: [NewColumn]
    public let addOptions: [NewOptions]
    public let renames: [Rename]
    public let view: View?

    /// The table's columns after this plan: renames, new options (coloured in turn), new columns. Nothing is removed.
    public func applied(to columns: [SpaceColumn]) -> [SpaceColumn] {
        var result = columns
        let color = { (i: Int) in SpaceOption.colors[(i + 4) % SpaceOption.colors.count] }
        for rename in renames {
            if let i = result.firstIndex(where: { $0.name.caseInsensitiveCompare(rename.from) == .orderedSame }) { result[i].name = String(rename.to.prefix(60)) }
        }
        for add in addOptions {
            guard let i = result.firstIndex(where: { $0.kind == .category && $0.name.caseInsensitiveCompare(add.column) == .orderedSame }) else { continue }
            var options = result[i].options ?? []
            for name in add.options where !options.contains(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
                options.append(SpaceOption(name: String(name.prefix(40)), color: color(options.count)))
            }
            result[i].options = options
        }
        for add in addColumns where !result.contains(where: { $0.name.caseInsensitiveCompare(add.name) == .orderedSame }) {
            let kind = SpaceColumn.Kind(rawValue: add.kind).flatMap { $0 == .file ? nil : $0 } ?? .text
            let options = kind == .category ? add.options.enumerated().map { SpaceOption(name: String($1.prefix(40)), color: color($0)) } : nil
            result.append(SpaceColumn(name: String(add.name.prefix(60)), kind: kind, options: options))
        }
        return Array(result.prefix(SpaceTable.columnLimit))
    }

    /// The proposed view, with column names turned into this table's ids (a filter on a Category matches its option).
    public func view(in columns: [SpaceColumn]) -> SpaceTableView? {
        guard let view else { return nil }
        let find = { (name: String?) in name.flatMap { n in columns.first { $0.name.caseInsensitiveCompare(n) == .orderedSame } } }
        let filters = view.filters.compactMap { f -> RowFilter? in
            guard let column = find(f.column), let op = RowFilter.Op(rawValue: f.op) else { return nil }
            let value = column.kind == .category ? column.options?.first { $0.name.caseInsensitiveCompare(f.value) == .orderedSame }?.id ?? "" : f.value
            return RowFilter(column: column.id, op: op, value: value)
        }
        return SpaceTableView(name: String(view.name.prefix(40)), kind: view.kind == "board" ? .board : .table,
                              groupBy: find(view.groupBy)?.id, filters: filters, sortColumn: find(view.sortColumn)?.id, sortAscending: view.sortAscending)
    }
}

extension SpaceTable {
    /// AI rows (column name → value) as cells (column id → value); a Category value becomes its option, adding the
    /// option when it's new. Returns the cells and the columns with any options added.
    public static func cells(from rows: [[String: String]], columns: [SpaceColumn]) -> (cells: [[String: String]], columns: [SpaceColumn]) {
        var columns = columns
        let cells = rows.map { row -> [String: String] in
            var out: [String: String] = [:]
            for (name, value) in row {
                // Files are only added by the owner, never from text.
                guard let i = columns.firstIndex(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }), columns[i].kind != .file else { continue }
                if columns[i].kind == .category {
                    var options = columns[i].options ?? []
                    if let option = options.first(where: { $0.name.caseInsensitiveCompare(value) == .orderedSame }) { out[columns[i].id] = option.id; continue }
                    let option = SpaceOption(name: String(value.prefix(40)), color: SpaceOption.colors[(options.count + 4) % SpaceOption.colors.count])
                    options.append(option)
                    columns[i].options = options
                    out[columns[i].id] = option.id
                } else {
                    out[columns[i].id] = String(value.prefix(cellLimit))
                }
            }
            return out
        }
        return (cells, columns)
    }
}

/// A card with a date, as Today, the Calendar page and the notch see it.
public struct DatedCard: Equatable, Sendable, Identifiable {
    public let rowID: String
    public let blockID: String
    public let spaceID: String
    public let title: String
    public let due: Date
    /// False when the card has a day but no time: it belongs to the whole day, with no notch cue.
    public let timed: Bool
    /// Ids on Today and in the notch start with "card:", so ticking one off knows it's a card.
    public var id: String { DatedCard.prefix + rowID }
    public static let prefix = "card:"
}

