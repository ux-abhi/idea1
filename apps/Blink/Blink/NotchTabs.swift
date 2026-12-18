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

struct NotchTabsView<Today: View>: View {
    let app: AppModel
    let clipboard: ClipboardStore
    let done: () -> Void
    @ViewBuilder let today: () -> Today
    @AppStorage("notch.tab") private var tab = NotchTab.today
    @AppStorage(NotchTabsShown.key) private var hiddenTabs = ""
    private var tabs: [NotchTab] { let hidden = NotchTabsShown.hidden(hiddenTabs); return NotchTab.allCases.filter { !hidden.contains($0) } }
    @Namespace private var pill
    @Environment(\.accessibilityReduceMotion) private var reduceMotion


    var body: some View {
        VStack(spacing: 12) {
            tabRow
            page
                .id(tab)
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 6)))
                .frame(maxWidth: .infinity, alignment: .top)
        }
        .padding(.horizontal, 14)
        .foregroundStyle(.white)
    }

    private var tabRow: some View {
        HStack(spacing: 8) {
            HStack(spacing: 2) {
                ForEach(tabs) { t in
                    Button {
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
            VStack(spacing: 10) {
                today()
                MacHealthCard()
            }
        case .todo: TodoPage(app: app)
        case .notes: NotesPage(app: app)
        case .habits: HabitsPage(app: app)
        case .timer: TimerPage(app: app)
        case .pocket: ClipboardPanel(store: clipboard, done: done)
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
    let app: AppModel
    @State private var asking = false

    private var events: [AgendaEvent] {
        app.agenda.events.filter { Calendar.current.isDateInToday($0.start) && $0.end > .now }
    }
    private struct Todo: Identifiable { let id: String; let title: String; let due: Date?; let timed: Bool }
    /// Reminders and older Blink tasks as one list: overdue and timed first (soonest first), then the ones without a date.
    private var todos: [Todo] {
        (app.allReminders.map { Todo(id: $0.id, title: $0.title, due: $0.due, timed: $0.timed) }
         + app.openTasks.map { Todo(id: $0.id, title: $0.title, due: $0.dueAt, timed: true) })
            .sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
    }

    var body: some View {
        VStack(spacing: 10) {
            TabAddField(prompt: "Add a to-do, like “call mum friday 5pm”") { text in
                let parsed = TaskInput.parse(text)
                // Without Reminders allowed, it's kept in Blink so nothing typed is lost.
                Task { await app.run(app.calendarAccess == .granted ? .remind(title: parsed.title, due: parsed.due)
                                                                    : .task(title: parsed.title, due: parsed.due)) }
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
            .frame(maxHeight: tabListHeight)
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
                        if app.notes.isEmpty { EmptyLine(text: "Notes you write stay on this Mac.") }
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
                .frame(maxHeight: tabListHeight)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct HabitsPage: View {
    let app: AppModel
    var body: some View {
        VStack(spacing: 10) {
            TabAddField(prompt: "Add a habit, like “Drink water”") { name in Task { await app.addHabit(name) } }
            ScrollView {
                VStack(spacing: 6) {
                    let today = app.habits.filter { app.isScheduledToday($0) }
                    if today.isEmpty { EmptyLine(text: "No habits for today. Add one above.") }
                    ForEach(today) { habit in
                        let answer = app.answerToday(habit)
                        let progress = app.progress(habit)
                        Row(title: habit.name, detail: progress.kept > 0 ? "kept \(progress.kept) of \(progress.of)" : nil) {
                            HStack(spacing: 6) {
                                answerButton("Done", .done, current: answer, tint: .green, habit: habit)
                                answerButton("Not today", .notToday, current: answer, tint: .white, habit: habit)
                                answerButton("Skip", .skipped, current: answer, tint: .white, habit: habit)
                            }
                        }
                    }
                }
            }
                .frame(maxHeight: tabListHeight)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Answering the same again clears it (§36.2: no guilt, easy to undo).
    private func answerButton(_ title: String, _ value: HabitAnswer, current: HabitAnswer?, tint: Color, habit: Habit) -> some View {
        let on = current == value
        return Button(title) { Task { await app.answer(habit, on ? nil : value) } }
            .buttonStyle(PressStyle())
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(on ? tint.opacity(tint == .white ? 0.3 : 0.85) : .white.opacity(0.08), in: .capsule)
            .foregroundStyle(on && tint == .green ? .black : .white)
            .accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct TimerPage: View {
    let app: AppModel
    var body: some View {
        if app.timer != nil || app.finishedTimer != nil {
            TimerCard(app: app)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                Text("Start a timer").font(.headline)
                HStack(spacing: 8) {
                    chip("Focus 25") { app.startFocus() }
                    ForEach([5, 10, 15, 30, 60], id: \.self) { m in chip("\(m) min") { app.startTimer(minutes: Double(m)) } }
                }
                Text("Or type “timer 20” in the bar.").font(.callout).foregroundStyle(.white.opacity(0.5))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func chip(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(PressStyle())
            .font(.callout.weight(.medium))
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(.white.opacity(0.1), in: .capsule)
            .overlay(Capsule().strokeBorder(.white.opacity(0.15), lineWidth: 0.5))
    }
}
#endif
