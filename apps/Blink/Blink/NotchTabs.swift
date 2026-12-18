// © Pexilim
#if os(macOS)
import BlinkKit
import SwiftUI

/// The open notch of Blink for Users (ADR-0007 §2): one tab per kind of thing, each with its own add.
enum NotchTab: String, CaseIterable, Identifiable {
    case today, todo, notes, habits, timer, pocket
    var id: Self { self }
    var title: String {
        switch self {
        case .today: "Today"
        case .todo: "To-do"
        case .notes: "Notes"
        case .habits: "Habits"
        case .timer: "Timer"
        case .pocket: "Pocket"
        }
    }
}

/// Long lists scroll inside their tab, so the open notch never grows past NotchModel.maxGlanceHeight.
private let tabListHeight: CGFloat = 230

extension EnvironmentValues {
    /// How much shorter the tab lists get while rows sit above them (a timer, an unsent invite, Undo): the open notch
    /// has a fixed most height, and anything below it can't be clicked.
    @Entry var tabListShrink: CGFloat = 0
}

struct NotchTabsView: View {
    let app: AppModel
    let clipboard: ClipboardStore
    let done: () -> Void
    var openInvite: () -> Void = {}
    @AppStorage("notch.tab") private var tab = NotchTab.today
    @AppStorage(NotchTabsShown.key) private var hiddenTabs = ""
    private var tabs: [NotchTab] { let hidden = NotchTabsShown.hidden(hiddenTabs); return NotchTab.allCases.filter { !hidden.contains($0) } }
    @Namespace private var pill

    /// The height the rows between the tab row and the page take (each about 46 pt with its spacing).
    private var aboveRows: CGFloat {
        let rows = (tab != .timer && (app.timer != nil || app.finishedTimer != nil) ? 1 : 0)
            + (app.meetDraft != nil ? 1 : 0) + (app.undoChip != nil ? 1 : 0)
        return CGFloat(rows) * 50
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion


    var body: some View {
        VStack(spacing: 12) {
            tabRow
            // A running or finished timer stays in reach from every tab: pause, stop, or jump to the Timer tab.
            if tab != .timer, app.timer != nil || app.finishedTimer != nil {
                TimerStrip(app: app) { withAnimation(reduceMotion ? nil : .smooth) { tab = .timer } }
                    .transition(.opacity)
            }
            if let draft = app.meetDraft {
                // A Meet invite that isn't sent yet: back to it, or let it go.
                HStack(spacing: 10) {
                    Image(systemName: "video.fill").foregroundStyle(.green)
                    Text("Invite not sent: \(draft.title)").font(.callout).lineLimit(1)
                    Spacer(minLength: 4)
                    Button("Finish", action: openInvite).buttonStyle(PressStyle()).font(.callout.weight(.semibold))
                        .padding(.horizontal, 12).padding(.vertical, 4).background(.blue, in: .capsule)
                    Button("Discard", systemImage: "xmark") { app.meetDraft = nil }
                        .labelStyle(.iconOnly).buttonStyle(PressStyle()).foregroundStyle(.white.opacity(0.6)).help("Discard")
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(.white.opacity(0.08), in: .capsule)
            }
            UndoChipRow(app: app) // "Done: … Undo" after ticking a to-do or removing a habit
            page
                .environment(\.tabListShrink, aboveRows)
                .id(tab)
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 6)))
                .frame(maxWidth: .infinity, alignment: .top)
        }
        .padding(.horizontal, 14)
        // Never taller than the notch's clickable area, and pinned to the top: too much content cuts the bottom
        // instead of pushing the tab row up under the camera.
        .frame(maxHeight: NotchModel.maxGlanceHeight, alignment: .top)
        .clipped()
        .foregroundStyle(.white)
    }

    private var tabRow: some View {
        HStack(spacing: 8) {
            HStack(spacing: 2) {
                ForEach(tabs) { t in
                    Button {
                        if AppModel.isNotchEdition, tab != t { app.play(.tap, enabledBy: AppModel.notchSoundKey) }
                        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : Tokens.Motion.morph.animation) { tab = t }
                    } label: {
                        Text(t.title)
                            .font(.subheadline.weight(tab == t ? .semibold : .regular))
                            .foregroundStyle(tab == t ? .white : .white.opacity(0.6))
                            .padding(.horizontal, 9).padding(.vertical, 5)
                            .background {
                                if tab == t {
                                    // The liquid-glass pill: one shape that slides between tabs.
                                    Capsule()
                                        .fill(.white.opacity(0.16))
                                        .overlay(Capsule().strokeBorder(.white.opacity(0.22), lineWidth: 0.5))
                                        .matchedGeometryEffect(id: "pill", in: pill)
                                }
                            }
                            .contentShape(.capsule)
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityAddTraits(tab == t ? .isSelected : [])
                }
            }
            .padding(3)
            .background(.white.opacity(0.06), in: .capsule)
            Spacer(minLength: 0)
            Button { app.openSettings() } label: {
                Image(systemName: "gearshape").font(.subheadline).frame(width: 28, height: 28)
                    .background(.white.opacity(0.08), in: .circle)
            }
            .buttonStyle(PressStyle())
            .help("Settings")
            .accessibilityLabel("Settings")
        }
    }

    @ViewBuilder
    private var page: some View {
        switch tabs.contains(tab) ? tab : .today { // a tab hidden in Settings opens Today
        case .today:
            ScrollView {
                CoffeeCard()
                NotchWidgetsView(app: app) // the Today tab is its widgets (design: Widgets for the notch)
            }
            .scrollIndicators(.automatic)
            .frame(maxHeight: max(tabListHeight + 50 - aboveRows, 90))
            .fixedSize(horizontal: false, vertical: true)
        case .todo: TodoPage(app: app)
        case .notes: NotesPage(app: app)
        case .habits: HabitsPage(app: app)
        case .timer: TimerPage(app: app)
        case .pocket: ClipboardPanel(store: clipboard, done: { app.play(.done, enabledBy: AppModel.notchSoundKey); done(); app.announce("Copied. Press ⌘V to paste.") })
        }
    }
}

/// Buttons dip to 97% and spring back, so a click feels physical (tokens: motion.spring.press).
struct PressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(configuration.isPressed && reduceMotion ? 0.9 : 1)
            .animation(Tokens.Motion.press.animation, value: configuration.isPressed)
    }
}

/// The add field at the top of a tab: type and press Return.
private struct TabAddField: View {
    let prompt: String
    let add: (String) -> Void
    @State private var text = ""

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "plus").foregroundStyle(.white.opacity(0.5))
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .onSubmit {
                    let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !value.isEmpty else { return }
                    add(value)
                    text = ""
                }
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(.white.opacity(0.08), in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.1), lineWidth: 0.5))
    }
}

/// A quiet line for a tab with nothing in it yet: what will appear, and how.
private struct EmptyLine: View {
    let text: String
    var body: some View {
        Text(text).font(.callout).foregroundStyle(.white.opacity(0.5)).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
    }
}

private struct Row<Trailing: View>: View {
    let title: String
    let detail: String?
    @ViewBuilder let trailing: () -> Trailing
    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body).lineLimit(1)
                if let detail { Text(detail).font(.caption).foregroundStyle(.white.opacity(0.55)) }
            }
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(.white.opacity(0.05), in: .rect(cornerRadius: 12))
    }
}


/// Tasks and reminders in one list (ADR-0007 amended): what's added goes to Apple Reminders, so it syncs to the iPhone and
/// a time makes it alert. Today's calendar events show on top; Blink tasks made before the merge stay until ticked.
private struct TodoPage: View {
    @Environment(\.tabListShrink) private var shrink
    let app: AppModel
    @State private var asking = false
    @State private var problem: String?

    private var events: [AgendaEvent] {
        app.agenda.events.filter { Calendar.current.isDateInToday($0.start) && $0.end > .now }
    }
    private var todos: [TodoEntry] { app.todos }

    var body: some View {
        VStack(spacing: 10) {
            TabAddField(prompt: "Add a to-do, like “call mum friday 5pm”") { text in
                let parsed = TaskInput.parse(text)
                // Without Reminders allowed, it's kept in Blink so nothing typed is lost.
                Task { problem = await app.run(app.calendarAccess == .granted ? .remind(title: parsed.title, due: parsed.due)
                                                                              : .task(title: parsed.title, due: parsed.due)) }
            }
            if let problem {
                Label(problem, systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if app.calendarAccess != .granted {
                HStack {
                    Text("Allow Calendar and Reminders to see your day and sync to-dos to your iPhone.")
                        .font(.callout).foregroundStyle(.white.opacity(0.6))
                    Spacer(minLength: 8)
                    Button(asking ? "Asking…" : "Allow") {
                        asking = true
                        Task { await app.connectCalendar(); asking = false }
                    }
                    .buttonStyle(PressStyle())
                    .font(.callout.weight(.semibold))
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(.white.opacity(0.14), in: .capsule)
                    .disabled(asking || app.calendarAccess == .denied)
                }
            }
            ScrollView {
                VStack(spacing: 6) {
                    if events.isEmpty && todos.isEmpty {
                        EmptyLine(text: "Nothing to do. Add a time and it reminds you, like a reminder.")
                    }
                    ForEach(events) { event in
                        HStack(spacing: 10) {
                            Image(systemName: "calendar").font(.title3).foregroundStyle(.blue).frame(width: 22)
                            Row(title: event.title,
                                detail: "\(event.start.formatted(date: .omitted, time: .shortened)) – \(event.end.formatted(date: .omitted, time: .shortened))") { EmptyView() }
                        }
                        .accessibilityElement(children: .combine)
                    }
                    ForEach(todos) { todo in
                        todoRow(title: todo.title, due: todo.due, timed: todo.timed) { await app.complete(id: todo.id) } // tasks or reminders by id
                    }
                }
            }
            .scrollIndicators(.automatic)
            .frame(maxHeight: max(tabListHeight - shrink, 80))
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func todoRow(title: String, due: Date?, timed: Bool, done: @escaping () async -> Void) -> some View {
        let overdue = due.map { timed ? $0 < .now : !Calendar.current.isDateInToday($0) && $0 < .now } ?? false
        let detail = due.map { date in
            let cal = Calendar.current
            // "Today 17:00", "Tomorrow", "Sun 10:00": the day as people say it.
            let day = cal.isDateInToday(date) ? "Today" : cal.isDateInTomorrow(date) ? "Tomorrow" : cal.isDateInYesterday(date) ? "Yesterday"
                : date.formatted(.dateTime.weekday(.abbreviated).day().month())
            let when = timed ? "\(day) \(date.formatted(date: .omitted, time: .shortened))" : day
            return overdue ? "Overdue · \(when)" : when
        }
        return HStack(spacing: 10) {
            Button { Task { await done() } } label: {
                Image(systemName: "circle").font(.title3).foregroundStyle(overdue ? .orange : .white.opacity(0.6))
            }
            .buttonStyle(PressStyle())
            .frame(width: 22)
            .accessibilityLabel("Mark \(title) done")
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body).lineLimit(1)
                    if let detail { Text(detail).font(.caption).foregroundStyle(overdue ? .orange : .white.opacity(0.55)) }
                }
                Spacer(minLength: 8)
                if timed && due != nil { Image(systemName: "bell").font(.caption).foregroundStyle(.white.opacity(0.4)).accessibilityLabel("Reminds you") }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(.white.opacity(0.05), in: .rect(cornerRadius: 12))
        }
    }
}

private struct NotesPage: View {
    @Environment(\.tabListShrink) private var shrink
    let app: AppModel
    @State private var editing: String?
    @State private var text = ""

    var body: some View {
        if let id = editing, let note = app.notes.first(where: { $0.id == id }) {
            VStack(alignment: .leading, spacing: 8) {
                Button { editing = nil } label: { Label("Notes", systemImage: "chevron.left").font(.callout) }
                    .buttonStyle(PressStyle()).foregroundStyle(.white.opacity(0.7))
                TextEditor(text: $text)
                    .font(.body)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(.white.opacity(0.06), in: .rect(cornerRadius: 12))
                    .onChange(of: text) { _, value in
                        var changed = note
                        let lines = value.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
                        changed.title = String(lines.first ?? "")
                        changed.body = lines.count > 1 ? String(lines[1]) : ""
                        app.edit(changed)
                    }
            }
            .onAppear { text = note.body.isEmpty ? note.title : note.title + "\n" + note.body }
        } else {
            VStack(spacing: 10) {
                TabAddField(prompt: "Write a note, or press ⌃⌥D to dictate") { text in
                    let note = app.create(.note, title: text)
                    self.text = note.title
                    editing = note.id
                }
                ScrollView {
                    VStack(spacing: 6) {
                        if let problem = app.appleNotesProblem { EmptyLine(text: problem) }
                        if app.notes.isEmpty { EmptyLine(text: "Notes you write are kept in Apple Notes, in a Blink folder, so they reach your iPhone too.") }
                        ForEach(app.notes) { note in
                            Button { editing = note.id } label: {
                                Row(title: note.title.isEmpty ? "New note" : note.title,
                                    detail: note.body.isEmpty ? nil : String(note.body.prefix(80))) {
                                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.white.opacity(0.4))
                                }
                            }
                            .buttonStyle(PressStyle())
                        }
                    }
                }
                .frame(maxHeight: max(tabListHeight - shrink, 80))
                .fixedSize(horizontal: false, vertical: true)
            }
            .task { await app.syncAppleNotes() } // picks up what changed in Notes since
        }
    }
}

/// Habits as a week of checkboxes (the owner's design): one row per habit, a box per day, days kept in a row joined by
/// a line. Click a box to tick it or clear it; right-click for Not today or Skip (§36.2: skips never break a run).
private struct HabitsPage: View {
    let app: AppModel
    var body: some View {
        VStack(spacing: 10) {
            TabAddField(prompt: "Add a habit, like “Drink water”") { name in Task { await app.addHabit(name) } }
            if app.habits.isEmpty {
                EmptyLine(text: "No habits yet. Add one above, and tick it off each day.")
            } else {
                HabitWeek(app: app)
            }
        }
    }
}

struct HabitWeek: View {
    /// A click on a day goes round: not answered (✕ once it's past) → done → skipped (–) → not answered.
    static func next(after answer: HabitAnswer?) -> HabitAnswer? {
        switch answer {
        case nil: .done
        case .done: .skipped
        case .skipped, .notToday: nil
        }
    }

    @Environment(\.tabListShrink) private var shrink
    let app: AppModel
    /// The emoji someone picked per habit, as JSON (habit id → emoji); a habit without one shows its first letter.
    @AppStorage("habits.icons") private var iconsRaw = ""
    @State private var editingIcon: String?
    #if DEBUG
    // Looking at it without a click: `open … --args -BlinkOpenNotch -notch.tab habits -BlinkHabitHistory`.
    @State private var history = ProcessInfo.processInfo.arguments.contains("-BlinkHabitHistory")
    #else
    @State private var history = false
    #endif
    private static let tints: [Color] = [.orange, .blue, .green, .purple, .pink, .teal, .yellow, .mint]

    private var days: [Date] {
        let cal = Calendar.current
        let start = cal.dateInterval(of: .weekOfYear, for: app.habitToday)?.start ?? app.habitToday
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 0) {
                Text(range).font(.headline).foregroundStyle(.white.opacity(0.6))
                Button { history = true } label: {
                    Image(systemName: "calendar").font(.callout).frame(width: 26, height: 26)
                        .background(.white.opacity(0.08), in: .circle)
                }
                .buttonStyle(PressStyle())
                .padding(.leading, 8)
                .help("Month and year")
                .accessibilityLabel("Habit history")
                .accessibilityHidden(false)
                .popover(isPresented: $history, arrowEdge: .bottom) { HabitHistoryView(app: app) }
                Spacer(minLength: 8)
                ForEach(days, id: \.self) { day in
                    Text(day.formatted(.dateTime.weekday(.narrow))).font(.caption.weight(.semibold))
                        .foregroundStyle(Calendar.current.isDate(day, inSameDayAs: app.habitToday) ? .white : .white.opacity(0.45))
                        .frame(width: Self.cell)
                        .accessibilityHidden(true)
                }
            }
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(app.habits) { habit in
                        row(habit, tint: Self.tint(for: habit.id))
                    }
                }
            }
            .scrollIndicators(.automatic)
            .frame(maxHeight: max(tabListHeight - 30 - shrink, 80))
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .background(.white.opacity(0.07), in: .rect(cornerRadius: Tokens.Radius.tile, style: .continuous))
    }

    private static let cell: CGFloat = 25

    /// "15–21 Dec", "29 Dec – 4 Jan" across months, in the Mac's own date style.
    private var range: String {
        guard let first = days.first, let last = days.last else { return "" }
        return (first..<last).formatted(.interval.day().month(.abbreviated))
    }

    private func row(_ habit: Habit, tint: Color) -> some View {
        let answers = days.map { app.habitAnswers[habit.id]?[HabitDay.key($0)] }
        return HStack(spacing: 0) {
            icon(habit, tint: tint)
            Text(habit.name).font(.body.weight(.medium)).lineLimit(1).padding(.leading, 10)
                .contextMenu {
                    Button("Remove Habit", role: .destructive) { Task { await app.archive(habit) } } // with Undo
                }
                .help("Right-click to remove")
            Spacer(minLength: 8)
            ForEach(Array(days.enumerated()), id: \.offset) { i, day in
                box(habit, day: day, answer: answers[i], tint: tint,
                    joinLeft: i > 0 && answers[i] == .done && answers[i - 1] == .done,
                    joinRight: i < 6 && answers[i] == .done && answers[i + 1] == .done)
            }
        }
    }

    private func box(_ habit: Habit, day: Date, answer: HabitAnswer?, tint: Color, joinLeft: Bool, joinRight: Bool) -> some View {
        let cal = Calendar.current
        let scheduled = habit.weekdays.contains(cal.component(.weekday, from: day))
        let open = scheduled && cal.startOfDay(for: day) <= cal.startOfDay(for: app.habitToday) && habit.canAnswer(day, fromWeekStart: true)
        let missed = open && answer == nil && cal.startOfDay(for: day) < cal.startOfDay(for: app.habitToday)
        let name = "\(habit.name), \(day.formatted(.dateTime.weekday(.wide)))"
        return ZStack {
            HStack(spacing: 0) { // the line joining days kept in a row
                Rectangle().fill(joinLeft ? tint : .clear).frame(height: 2)
                Rectangle().fill(joinRight ? tint : .clear).frame(height: 2)
            }
            Button {
                Task { await app.answer(habit, Self.next(after: answer), on: day) }
            } label: {
                // A glass block: faded until kept, then filled with the habit's colour and a check.
                let done = answer == .done
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(done ? AnyShapeStyle(tint.gradient) : AnyShapeStyle(tint.opacity(open ? 0.18 : 0.08)))
                    .overlay {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(LinearGradient(colors: [.white.opacity(done ? 0.35 : 0.12), .clear], startPoint: .top, endPoint: .center))
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(.white.opacity(done ? 0.35 : 0.1), lineWidth: 0.5)
                    }
                    .overlay {
                        switch answer {
                        case .skipped, .notToday: Image(systemName: "minus").font(.system(size: 8, weight: .bold)).foregroundStyle(.white.opacity(0.5))
                        case nil where missed: Image(systemName: "xmark").font(.system(size: 7, weight: .bold)).foregroundStyle(.white.opacity(0.35))
                        case .done, nil: EmptyView() // kept is just the filled box
                        }
                    }
                    .shadow(color: done ? tint.opacity(0.45) : .clear, radius: 3)
                    .frame(width: 17, height: 17)
                    .contentShape(.rect)
            }
            .buttonStyle(PressStyle())
            .disabled(!open)
            .contextMenu {
                Button("Not today") { Task { await app.answer(habit, .notToday, on: day) } }
                Button("Skip") { Task { await app.answer(habit, .skipped, on: day) } }
                if answer != nil { Button("Clear") { Task { await app.answer(habit, nil, on: day) } } }
            }
            .accessibilityLabel(name)
            .accessibilityValue(answer == .done ? "Done" : answer == .skipped ? "Skipped" : answer == .notToday ? "Not today" : missed ? "Missed" : scheduled ? "Not done" : "Rest day")
            .accessibilityAddTraits(answer == .done ? .isSelected : [])
        }
        .frame(width: Self.cell, height: 28)
        .opacity(scheduled ? 1 : 0.35)
    }

    /// The habit's emoji, or the first letter of its name. Click it to pick an emoji.
    private func icon(_ habit: Habit, tint: Color) -> some View {
        let emoji = Self.icons(iconsRaw)[habit.id]
        return Button { editingIcon = habit.id } label: {
            Text(emoji ?? Self.letter(habit.name))
                .font(emoji == nil ? .callout.weight(.bold) : .title3)
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(tint.opacity(0.2), in: .rect(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("Icon for \(habit.name)")
        .accessibilityHint("Pick an emoji")
        .popover(isPresented: Binding(get: { editingIcon == habit.id }, set: { if !$0 { editingIcon = nil } })) {
            IconEditor(current: emoji) { picked in
                var icons = Self.icons(iconsRaw)
                icons[habit.id] = picked
                iconsRaw = Self.raw(icons)
            }
        }
    }

    /// A colour that stays with the habit (from its id), so removing another habit doesn't repaint the rest.
    static func tint(for id: String) -> Color {
        tints[id.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF } % tints.count]
    }

    /// The first letter, capitalised ("Drink water" → "D").
    static func letter(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespaces).first.map { String($0).uppercased() } ?? "•"
    }

    static func icons(_ raw: String) -> [String: String] {
        (try? JSONDecoder().decode([String: String].self, from: Data(raw.utf8))) ?? [:]
    }

    static func raw(_ icons: [String: String]) -> String {
        (try? JSONEncoder().encode(icons)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }
}

/// The habit calendar: one habit at a time, picked from chips at the top. Month: click a day to tick it or undo it.
/// Year: every day of the year as a small square. Everything comes from this Mac.
private struct HabitHistoryView: View {
    let app: AppModel
    enum Span: String, CaseIterable { case week = "Week", month = "Month", year = "Year" }
    @State private var span = Span.week
    @State private var habitID: String?
    @State private var anchor = Date.now
    @AppStorage("habits.icons") private var iconsRaw = ""
    private let cal = Calendar.current

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Button("Earlier", systemImage: "chevron.left") { move(-1) }.labelStyle(.iconOnly).buttonStyle(.borderless)
                Text(title).font(.headline).monospacedDigit()
                Button("Later", systemImage: "chevron.right") { move(1) }.labelStyle(.iconOnly).buttonStyle(.borderless)
                    .disabled(!canGoLater)
                Spacer()
                Picker("Show", selection: $span) { ForEach(Span.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 180)
            }
            if habit == nil {
                Text("Add a habit to see it here.").foregroundStyle(.secondary)
            } else if span == .week {
                weekCard
            } else {
                chips
                if span == .month { month } else { year }
                Text(summary).font(.callout).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(width: span == .month ? 340 : span == .week ? 540 : 650)
    }

    private func icon(_ h: Habit) -> String { HabitWeek.icons(iconsRaw)[h.id] ?? HabitWeek.letter(h.name) }

    /// One square per habit: filled when kept today, dashed while still to do; the one shown has a ring. Click to show it.
    private var chips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(app.habits) { h in
                    let on = h.id == habit?.id
                    let t = HabitWeek.tint(for: h.id)
                    let doneToday = app.answerToday(h) == .done
                    Button { habitID = h.id } label: {
                        Text(icon(h)).font(.system(size: 15, weight: .bold)).foregroundStyle(t)
                            .frame(width: 30, height: 30)
                            .background(doneToday ? t.opacity(0.3) : .clear, in: .rect(cornerRadius: 9, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(doneToday ? .clear : .white.opacity(0.3), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                            }
                            .overlay { if on { RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(t, lineWidth: 2).padding(-3) } }
                            .padding(3)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .help(h.name)
                    .accessibilityLabel(h.name)
                    .accessibilityValue(doneToday ? "Done today" : "Not done today")
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
                if let habit { Text(habit.name).font(.callout.weight(.semibold)).lineLimit(1).padding(.leading, 6) }
            }
        }
        .scrollIndicators(.never)
    }

    // MARK: Week

    private var weekDays: [Date] {
        let start = cal.dateInterval(of: .weekOfYear, for: anchor)?.start ?? anchor
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
    }

    /// After the widget board's habit card: the run on the left; today's count, the habits and the week on the right.
    private var weekCard: some View {
        let todayDue = app.habits.filter(app.isScheduledToday)
        let doneToday = todayDue.filter { app.answerToday($0) == .done }.count
        let week = habit.map { HabitHistory.kept($0, answers: app.habitAnswers[$0.id] ?? [:],
                                                 in: DateInterval(start: weekDays[0], end: weekDays[6].addingTimeInterval(86_400)),
                                                 today: app.habitToday, calendar: cal) } ?? (kept: 0, counted: 0)
        return HStack(spacing: 14) {
            VStack(spacing: 4) {
                ZStack {
                    Circle().stroke(.white.opacity(0.1), lineWidth: 8)
                    Circle().trim(from: 0, to: week.counted == 0 ? 0 : Double(week.kept) / Double(week.counted))
                        .stroke(tint, style: StrokeStyle(lineWidth: 8, lineCap: .round)).rotationEffect(.degrees(-90))
                    Text(habit.map(icon) ?? "").font(.title2.weight(.bold)).foregroundStyle(tint)
                }
                .frame(width: 76, height: 76)
                let streak = habit.map { app.progress($0).streak } ?? 0
                Text(streak == 1 ? "1 day" : "\(streak) days").font(.title2.bold()).padding(.top, 6)
                Text("habit run").font(.caption).foregroundStyle(.secondary)
            }
            .frame(width: 140)
            .frame(maxHeight: .infinity)
            .background(.white.opacity(0.06), in: .rect(cornerRadius: 18, style: .continuous))
            .accessibilityElement(children: .combine)

            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(doneToday)").font(.system(size: 34, weight: .bold, design: .rounded))
                    Text("/ \(todayDue.count) habits today").font(.title3).foregroundStyle(.secondary)
                }
                Capsule().fill(.white.opacity(0.08)).frame(height: 10)
                    .overlay(alignment: .leading) {
                        GeometryReader { g in
                            Capsule().fill(.white)
                                .frame(width: todayDue.isEmpty ? 0 : g.size.width * Double(doneToday) / Double(todayDue.count))
                        }
                    }
                    .accessibilityHidden(true)
                chips
                HStack(spacing: 0) {
                    ForEach(weekDays, id: \.self) { day in weekDot(day).frame(maxWidth: .infinity) }
                }
                .padding(.vertical, 10)
                .background(.white.opacity(0.06), in: .rect(cornerRadius: 16, style: .continuous))
                Text(week.counted == 0 ? "Nothing to count yet this week" : "\(week.kept) of \(week.counted) days kept this week")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// A day of the week: filled with a check when kept; click to tick it or undo it.
    private func weekDot(_ day: Date) -> some View {
        let open = due(day)
        let a = answer(day)
        let done = a == .done
        let today = cal.isDate(day, inSameDayAs: app.habitToday)
        let missed = open && a == nil && !today
        return Button {
            guard let habit else { return }
            Task { await app.answer(habit, HabitWeek.next(after: a), on: day) }
        } label: {
            VStack(spacing: 5) {
                ZStack {
                    Circle().fill(done ? tint : .white.opacity(open ? 0.1 : 0.04)).frame(width: 30, height: 30)
                        .shadow(color: done ? tint.opacity(0.5) : .clear, radius: 5)
                    if done {
                        Image(systemName: "checkmark").font(.caption.weight(.heavy)).foregroundStyle(.white)
                    } else if a == .skipped || a == .notToday {
                        Image(systemName: "minus").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                    } else if missed {
                        Image(systemName: "xmark").font(.caption2.weight(.bold)).foregroundStyle(.tertiary)
                    }
                }
                Text(day.formatted(.dateTime.weekday(.abbreviated))).font(.caption)
                    .foregroundStyle(today ? .primary : .secondary).fontWeight(today ? .bold : .regular)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!open)
        .accessibilityLabel(day.formatted(date: .complete, time: .omitted))
        .accessibilityValue(done ? "Done" : a == .skipped ? "Skipped" : a == .notToday ? "Not today" : missed ? "Missed" : open ? "Not done" : "Not due")
    }

    /// The habit shown: the one picked, else the first.
    private var habit: Habit? { app.habits.first { $0.id == habitID } ?? app.habits.first }
    private var tint: Color { habit.map { HabitWeek.tint(for: $0.id) } ?? .green }

    private func answer(_ day: Date) -> HabitAnswer? {
        habit.flatMap { app.habitAnswers[$0.id]?[HabitDay.key(day, calendar: cal)] }
    }

    /// Due that day: on one of its weekdays, not before it was made, not in the future.
    private func due(_ day: Date) -> Bool {
        guard let habit, cal.startOfDay(for: day) <= cal.startOfDay(for: app.habitToday) else { return false }
        return habit.weekdays.contains(cal.component(.weekday, from: day)) && habit.canAnswer(day, fromWeekStart: true, calendar: cal)
    }

    private func fill(_ day: Date) -> Color {
        guard due(day) else { return .primary.opacity(0.04) }
        return answer(day) == .done ? tint : .primary.opacity(0.12)
    }

    // MARK: Month

    private var monthDays: [Date] {
        guard let range = cal.range(of: .day, in: .month, for: anchor),
              let first = cal.date(from: cal.dateComponents([.year, .month], from: anchor)) else { return [] }
        return range.compactMap { cal.date(byAdding: .day, value: $0 - 1, to: first) }
    }

    private var month: some View {
        let days = monthDays
        let blanks = days.first.map { (cal.component(.weekday, from: $0) - cal.firstWeekday + 7) % 7 } ?? 0
        let symbols = cal.veryShortStandaloneWeekdaySymbols
        let ordered = Array(symbols[(cal.firstWeekday - 1)...] + symbols[..<(cal.firstWeekday - 1)])
        return LazyVGrid(columns: Array(repeating: GridItem(.fixed(40), spacing: 4), count: 7), spacing: 4) {
            ForEach(Array(ordered.enumerated()), id: \.offset) { _, s in
                Text(s).font(.caption.weight(.semibold)).foregroundStyle(.secondary).accessibilityHidden(true)
            }
            ForEach(0..<blanks, id: \.self) { _ in Color.clear.frame(height: 40) }
            ForEach(days, id: \.self) { day in
                let today = cal.isDate(day, inSameDayAs: app.habitToday)
                let open = due(day)
                let done = answer(day) == .done
                Button {
                    guard let habit else { return }
                    Task { await app.answer(habit, HabitWeek.next(after: answer(day)), on: day) }
                } label: {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(fill(day))
                        .overlay(alignment: .bottomTrailing) { // – skipped, ✕ missed
                            let a = answer(day)
                            let mark = a == .skipped || a == .notToday ? "minus" : open && a == nil && !today ? "xmark" : nil
                            if let mark { Image(systemName: mark).font(.system(size: 7, weight: .bold)).foregroundStyle(.tertiary).padding(4) }
                        }
                        .overlay {
                            Text(day.formatted(.dateTime.day())).font(.callout.weight(today || done ? .bold : .regular)).monospacedDigit()
                                .foregroundStyle(done ? .white : open ? .primary : .secondary)
                        }
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.primary.opacity(today ? 0.8 : 0), lineWidth: 1.5))
                        .frame(height: 40)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(!open)
                .accessibilityLabel(day.formatted(date: .complete, time: .omitted))
                .accessibilityValue(done ? "Done" : answer(day) == .skipped ? "Skipped" : answer(day) == .notToday ? "Not today" : open ? "Not done" : "Not due")
                .accessibilityAddTraits(done ? .isSelected : [])
            }
        }
    }

    // MARK: Year

    private var year: some View {
        let y = cal.component(.year, from: anchor)
        let jan1 = cal.date(from: DateComponents(year: y, month: 1, day: 1)) ?? anchor
        let start = cal.dateInterval(of: .weekOfYear, for: jan1)?.start ?? jan1
        let size: CGFloat = 9, gap: CGFloat = 2
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: gap) {
                ForEach(0..<53, id: \.self) { w in
                    let week = cal.date(byAdding: .day, value: w * 7, to: start) ?? start
                    let firstOfMonth = (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: week) }
                        .first { cal.component(.day, from: $0) == 1 && cal.component(.year, from: $0) == y }
                    Text(firstOfMonth?.formatted(.dateTime.month(.abbreviated)) ?? "")
                        .font(.caption2).foregroundStyle(.secondary).fixedSize().frame(width: size, alignment: .leading)
                }
            }
            HStack(alignment: .top, spacing: gap) {
                ForEach(0..<53, id: \.self) { w in
                    VStack(spacing: gap) {
                        ForEach(0..<7, id: \.self) { d in
                            let day = cal.date(byAdding: .day, value: w * 7 + d, to: start) ?? start
                            RoundedRectangle(cornerRadius: 2)
                                .fill(cal.component(.year, from: day) == y ? fill(day) : .clear)
                                .frame(width: size, height: size)
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(y): \(summary)")
    }

    // MARK: Header

    private var title: String {
        switch span {
        case .week: guard let f = weekDays.first, let l = weekDays.last else { return "" }
            return (f..<l).formatted(.interval.day().month(.abbreviated))
        case .month: return anchor.formatted(.dateTime.month(.wide).year())
        case .year: return anchor.formatted(.dateTime.year())
        }
    }

    private var unit: Calendar.Component { span == .week ? .weekOfYear : span == .month ? .month : .year }

    private var canGoLater: Bool {
        let unit = self.unit
        return cal.compare(anchor, to: app.habitToday, toGranularity: unit) == .orderedAscending
    }

    private func move(_ by: Int) {
        anchor = cal.date(byAdding: unit, value: by, to: anchor) ?? anchor
    }

    /// "18 of 26 days kept", by HabitHistory's rules.
    private var summary: String {
        let unit = self.unit
        guard let habit, let interval = cal.dateInterval(of: unit, for: anchor) else { return "" }
        let r = HabitHistory.kept(habit, answers: app.habitAnswers[habit.id] ?? [:], in: interval, today: app.habitToday, calendar: cal)
        return r.counted == 0 ? "Nothing to count yet" : "\(r.kept) of \(r.counted) days kept"
    }
}

/// A grid of habit emojis: one click picks and closes. Any other can be typed or pasted; Use Letter goes back to the
/// first letter.
private struct IconEditor: View {
    let current: String?
    let save: (String?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""

    static let common = ["💧", "🏃", "🚶", "🧘", "💪", "📚", "✍️", "🧠", "😴", "🛏️", "🦷", "💊",
                         "🥗", "🍎", "☕️", "🚭", "📵", "💰", "🧹", "🌱", "☀️", "🎸", "🎨", "🙏"]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(32), spacing: 4), count: 6), spacing: 4) {
                ForEach(Self.common, id: \.self) { emoji in
                    Button { pick(emoji) } label: {
                        Text(emoji).font(.title2).frame(width: 32, height: 32)
                            .background(current == emoji ? Color.accentColor.opacity(0.3) : .clear, in: .rect(cornerRadius: 7))
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(current == emoji ? .isSelected : [])
                }
            }
            HStack {
                // Any other emoji: typed or pasted here. Blink never opens the Mac's emoji window itself: that window
                // stays tied to the app and pops back up whenever Blink becomes active (Settings, onboarding).
                TextField("Other", text: $text, prompt: Text("Other"))
                    .textFieldStyle(.roundedBorder).frame(width: 64)
                    .onChange(of: text) { _, new in if let last = new.last, !last.isASCII { pick(String(last)) } }
                    .help("Type or paste any emoji")
                    .accessibilityLabel("Other emoji")
                Spacer()
                Button("Use Letter") { save(nil); dismiss() }
            }
            .controlSize(.small)
        }
        .padding(12)
    }

    private func pick(_ emoji: String) {
        save(emoji)
        dismiss()
    }
}

/// One line for a running or finished timer, shown above the other tabs.
private struct TimerStrip: View {
    let app: AppModel
    let open: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: open) {
                HStack(spacing: 8) {
                    Image(systemName: app.timer?.kind == .focus ? "brain.head.profile" : "timer").foregroundStyle(.mint)
                    if let timer = app.timer {
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            Text(FocusTimer.clock(timer.remaining(now: context.date)))
                                .font(.headline.monospacedDigit())
                                .contentTransition(.numericText(countsDown: true))
                        }
                        Text(timer.isPaused ? "Paused" : timer.label).font(.callout).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                    } else if let done = app.finishedTimer {
                        Text(done.kind == .timer ? "Time's up" : done.kind == .focus ? "Focus done" : "Break's over").font(.headline)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(PressStyle())
            .help("Open the timer")
            if let timer = app.timer {
                iconButton(timer.isPaused ? "Resume" : "Pause", timer.isPaused ? "play.fill" : "pause.fill") {
                    timer.isPaused ? app.resumeTimer() : app.pauseTimer()
                }
                iconButton("Stop", "stop.fill") { app.stopTimer() }
            } else {
                iconButton("Done", "checkmark") { app.dismissFinishedTimer() }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(.white.opacity(0.08), in: .capsule)
    }

    private func iconButton(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(title, systemImage: symbol, action: action)
            .labelStyle(.iconOnly)
            .buttonStyle(PressStyle())
            .frame(width: 30, height: 30)
            .background(.white.opacity(0.12), in: .circle)
            .help(title)
    }
}

/// The Timer tab, after the widget board's dial: a full ring of ticks with the minutes typed in its middle and Start
/// beside it; while running, the ring empties as time goes, with pause, +5 and stop.
private struct TimerPage: View {
    let app: AppModel
    @AppStorage("timer.customMinutes") private var minutes = 20
    /// What's in the ring's box: digits only, up to 3; empty shows a faint 0 and Start waits.
    @State private var entry: String
    @FocusState private var typing: Bool
    private var typed: Int? { Int(entry).flatMap { $0 > 0 ? min($0, 240) : nil } }

    init(app: AppModel) {
        self.app = app
        let saved = UserDefaults.standard.integer(forKey: "timer.customMinutes")
        _entry = State(initialValue: (1...240).contains(saved) ? String(saved) : "20") // the last one used, else 20
    }

    var body: some View {
        if let timer = app.timer {
            running(timer)
        } else if app.finishedTimer != nil {
            TimerCard(app: app)
        } else {
            setUp
        }
    }

    private var setUp: some View {
        HStack(spacing: 22) {
            ZStack {
                TimerDial(lit: Double(min(typed ?? 0, 60)) / 60, tint: .orange)
                VStack(spacing: 0) {
                    TextField("", text: $entry)
                        .textFieldStyle(.plain)
                        .font(.system(size: 40, weight: .semibold, design: .rounded).monospacedDigit())
                        .multilineTextAlignment(.center)
                        .frame(width: 96)
                        // macOS doesn't centre a field's placeholder, so the faint 0 is drawn here, centred.
                        .background {
                            if entry.isEmpty {
                                Text("0").font(.system(size: 40, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.25)).allowsHitTesting(false)
                            }
                        }
                        .focused($typing)
                        .onSubmit(start)
                        .onChange(of: entry) { _, new in
                            let digits = String(new.filter(\.isWholeNumber).prefix(3))
                            if digits != new { entry = digits }
                            if let typed { minutes = typed }
                        }
                        .accessibilityLabel("Minutes")
                    Text("min").font(.callout).foregroundStyle(.white.opacity(0.5))
                }
            }
            .frame(width: 160, height: 160)
            .contentShape(.circle)
            .onTapGesture { typing = true }

            VStack(alignment: .leading, spacing: 12) {
                Text("Set a timer").font(.headline)
                HStack(spacing: 8) {
                    ForEach([5, 10, 15, 30, 60], id: \.self) { m in
                        chip("\(m)", on: typed == m) { entry = String(m) }
                    }
                }
                HStack(spacing: 8) {
                    Button(action: start) {
                        Label("Start", systemImage: "play.fill").font(.callout.weight(.semibold))
                            .padding(.horizontal, 18).padding(.vertical, 8)
                            .foregroundStyle(.black).background(.white, in: .capsule)
                    }
                    .buttonStyle(PressStyle())
                    .keyboardShortcut(.defaultAction)
                    .disabled(typed == nil)
                    .opacity(typed == nil ? 0.4 : 1)
                    chip("Focus 25", on: false) { app.startFocus() }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func running(_ timer: FocusTimer) -> some View {
        HStack(spacing: 22) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let left = timer.remaining(now: context.date)
                ZStack {
                    TimerDial(lit: timer.duration > 0 ? left / timer.duration : 0,
                              tint: left <= 60 && !timer.isPaused ? .orange : timer.kind == .focus ? .mint : .cyan)
                    VStack(spacing: 2) {
                        Text(FocusTimer.clock(left))
                            .font(.system(size: 34, weight: .semibold, design: .rounded).monospacedDigit())
                            .contentTransition(.numericText(countsDown: true))
                        Text(timer.isPaused ? "Paused" : timer.label).font(.callout)
                            .foregroundStyle(timer.isPaused ? AnyShapeStyle(.orange) : AnyShapeStyle(.white.opacity(0.5)))
                    }
                }
                .opacity(timer.isPaused ? 0.6 : 1)
            }
            .frame(width: 160, height: 160)
            .accessibilityElement(children: .combine)

            VStack(alignment: .leading, spacing: 10) {
                Button(action: { timer.isPaused ? app.resumeTimer() : app.pauseTimer() }) {
                    Label(timer.isPaused ? "Resume" : "Pause", systemImage: timer.isPaused ? "play.fill" : "pause.fill")
                        .font(.callout.weight(.semibold))
                        .padding(.horizontal, 18).padding(.vertical, 8)
                        .foregroundStyle(.black).background(.white, in: .capsule)
                }
                .buttonStyle(PressStyle())
                HStack(spacing: 8) {
                    chip("+5 min", on: false) { app.addToTimer(minutes: 5) }
                    chip("Stop", on: false) { app.stopTimer() }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func start() {
        guard let typed else { return }
        typing = false
        app.startTimer(minutes: Double(typed))
    }

    private func chip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(PressStyle())
            .font(.callout.weight(.medium))
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(.white.opacity(on ? 0.25 : 0.1), in: .capsule)
            .overlay(Capsule().strokeBorder(.white.opacity(on ? 0.4 : 0.15), lineWidth: 0.5))
    }
}

/// A full ring of 60 ticks, every fifth one longer; the first `lit` share of them glow in `tint`.
private struct TimerDial: View {
    let lit: Double
    let tint: Color

    var body: some View {
        Canvas { context, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = min(size.width, size.height) / 2 - 2
            for i in 0..<60 {
                let a = Double(i) / 60 * 2 * .pi - .pi / 2
                let inner = r - (i.isMultiple(of: 5) ? 14 : 9)
                var tick = Path()
                tick.move(to: CGPoint(x: c.x + cos(a) * inner, y: c.y + sin(a) * inner))
                tick.addLine(to: CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r))
                let on = Double(i) < (lit * 60).rounded(.up)
                context.stroke(tick, with: .color(on ? tint : .white.opacity(0.15)),
                               style: StrokeStyle(lineWidth: i.isMultiple(of: 5) ? 3 : 2, lineCap: .round))
            }
        }
        .accessibilityHidden(true)
    }
}
#endif
