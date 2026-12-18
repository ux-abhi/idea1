// © Pexilim
#if os(macOS)
import BlinkKit
import SwiftUI

/// The Today tab's widgets (design: Widgets for the notch). One family: same corner, same label row, one big number,
/// one picture of the data at the bottom. Wide ones take the row; two small ones share it. A widget with nothing to
/// show stays out of the way.
enum NotchWidget: String, CaseIterable, Identifiable {
    case meeting, habits, music, todo, reminder, mac
    var id: Self { self }
    var title: String {
        switch self {
        case .meeting: "Next meeting"
        case .habits: "Habits"
        case .music: "Music"
        case .todo: "Next to-do"
        case .reminder: "Next reminder"
        case .mac: "This Mac"
        }
    }
    var icon: String {
        switch self {
        case .meeting: "video.fill"
        case .habits: "checkmark.circle.fill"
        case .music: "music.note"
        case .todo: "checkmark.square.fill"
        case .reminder: "bell.fill"
        case .mac: "cpu"
        }
    }
    var tint: Color {
        switch self {
        case .meeting: .green
        case .habits: .green
        case .music: .pink
        case .todo: .orange
        case .reminder: .orange
        case .mac: .indigo
        }
    }
    var isSmall: Bool { self == .todo || self == .reminder }

    /// Settings › Widgets: the shown ones in order, as "meeting,habits,…"; unknown names are ignored.
    static let key = "notch.widgets"
    static let defaultRaw = allCases.map(\.rawValue).joined(separator: ",")
    static func shown(_ raw: String) -> [NotchWidget] {
        var seen = Set<NotchWidget>()
        return raw.split(separator: ",").compactMap { NotchWidget(rawValue: String($0)) }.filter { seen.insert($0).inserted }
    }

    /// Rows for the grid: a small widget pairs with the small one right after it, otherwise it takes the row alone.
    static func rows(_ widgets: [NotchWidget]) -> [[NotchWidget]] {
        var rows: [[NotchWidget]] = []
        for widget in widgets {
            if widget.isSmall, let last = rows.last, last.count == 1, last[0].isSmall { rows[rows.count - 1].append(widget) }
            else { rows.append([widget]) }
        }
        return rows
    }
}

/// One to-do for the To-do tab and its widget: an Apple Reminder or an older Blink task.
struct TodoEntry: Identifiable { let id: String; let title: String; let due: Date?; let timed: Bool }

extension AppModel {
    /// Reminders and older Blink tasks as one list: overdue and timed first (soonest first), then the ones without a date.
    var todos: [TodoEntry] {
        (allReminders.map { TodoEntry(id: $0.id, title: $0.title, due: $0.due, timed: $0.timed) }
         + openTasks.map { TodoEntry(id: $0.id, title: $0.title, due: $0.dueAt, timed: true) })
            .sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
    }
}

struct NotchWidgetsView: View {
    let app: AppModel
    @AppStorage(NotchWidget.key) private var raw = NotchWidget.defaultRaw
    @State private var music: NowPlaying?

    private var nextMeeting: AgendaEvent? {
        app.agenda.events.first { !$0.allDay && $0.end > .now && Calendar.current.isDateInToday($0.start) }
    }
    private var nextReminder: TodoEntry? {
        app.todos.first { $0.timed && ($0.due.map { $0 > .now && Calendar.current.isDateInToday($0) } ?? false) }
    }

    /// Only widgets that have something to show.
    private var visible: [NotchWidget] {
        NotchWidget.shown(raw).filter { widget in
            switch widget {
            case .meeting: nextMeeting != nil
            case .habits, .mac: true
            case .music: music != nil
            case .todo: !app.todos.isEmpty
            case .reminder: nextReminder != nil
            }
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            ForEach(NotchWidget.rows(visible), id: \.self) { row in
                HStack(spacing: 10) {
                    ForEach(row) { widget($0) }
                }
            }
        }
        .task {
            #if DEBUG
            if let sample = SampleData.nowPlaying { music = sample; return }
            #endif
            guard NotchWidget.shown(raw).contains(.music) else { return }
            while !Task.isCancelled {
                music = NowPlaying.read()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    @ViewBuilder
    private func widget(_ widget: NotchWidget) -> some View {
        switch widget {
        case .meeting: if let nextMeeting { MeetingWidget(event: nextMeeting) }
        case .habits: HabitsWidget(app: app)
        case .music: if let track = music { MusicWidget(track: track) { music = NowPlaying.read() } }
        case .todo: if let first = app.todos.first { TodoWidget(todo: first, count: app.todos.count) { Task { await app.complete(id: first.id) } } }
        case .reminder: if let nextReminder { ReminderWidget(app: app, todo: nextReminder) }
        case .mac: MacHealthCard() // its dials are cards already
        }
    }
}

// MARK: - The family look

private struct WidgetLabel: View {
    let widget: NotchWidget
    var text: String?
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: widget.icon).font(.caption2.weight(.bold)).foregroundStyle(.white)
                .frame(width: 18, height: 18).background(widget.tint, in: .rect(cornerRadius: 5))
            Text(text ?? widget.title).font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.7))
        }
    }
}

extension View {
    /// The widget surface: one radius and fill for the whole family.
    func widgetCard() -> some View {
        padding(14)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(.white.opacity(0.07), in: .rect(cornerRadius: Tokens.Radius.tile, style: .continuous))
    }
}

private func until(_ date: Date) -> String {
    let minutes = max(0, Int(date.timeIntervalSinceNow / 60))
    return minutes < 60 ? "\(minutes) min" : "\(minutes / 60) h \(minutes % 60)"
}

// MARK: - Widgets

private struct MeetingWidget: View {
    let event: AgendaEvent
    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { _ in
            let now = Date.now
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    WidgetLabel(widget: .meeting, text: "\(event.url?.host()?.contains("meet.google") == true ? "Google Meet · " : "")\(event.start.formatted(date: .omitted, time: .shortened)) – \(event.end.formatted(date: .omitted, time: .shortened))")
                    Spacer()
                    if let url = event.url {
                        Button("Join") { NSWorkspace.shared.open(url) }
                            .buttonStyle(PressStyle()).font(.callout.weight(.semibold))
                            .padding(.horizontal, 12).padding(.vertical, 4).background(.blue, in: .capsule)
                    }
                }
                Text(event.title).font(.title3.weight(.bold)).lineLimit(1)
                HStack(spacing: 8) {
                    Text(event.start <= now ? "Now" : until(event.start))
                        .font(.headline).foregroundStyle(.black)
                        .padding(.horizontal, 10).padding(.vertical, 3).background(.white, in: .rect(cornerRadius: 8))
                    if !event.attendees.isEmpty {
                        Text(event.attendees.prefix(2).joined(separator: ", ") + (event.attendees.count > 2 ? " +\(event.attendees.count - 2)" : "") + " and you")
                            .font(.caption).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                    }
                }
            }
            .accessibilityElement(children: .combine)
        }
        .widgetCard()
    }
}

private struct HabitsWidget: View {
    let app: AppModel
    var body: some View {
        if app.habits.isEmpty {
            VStack(spacing: 4) {
                Image(systemName: "plus").font(.headline).frame(width: 30, height: 30).background(.white.opacity(0.15), in: .circle)
                Text("Add a habit").font(.headline)
                Text("Type “habit drink water” in Habits").font(.caption).foregroundStyle(.white.opacity(0.55))
            }
            .frame(maxWidth: .infinity)
            .widgetCard()
        } else {
            content.widgetCard()
        }
    }

    private var content: some View {
        let today = app.habits.filter { app.isScheduledToday($0) }
        let done = today.filter { app.answerToday($0) == .done || app.answerToday($0) == .skipped }.count
        let best = app.habits.map { app.progress($0).streak }.max() ?? 0
        return HStack(alignment: .top, spacing: 14) {
            if best > 0 {
                VStack(spacing: 2) {
                    Text("\(best)").font(.system(.title, design: .rounded).weight(.bold)).contentTransition(.numericText())
                    Text(best == 1 ? "day run" : "days run").font(.caption2).foregroundStyle(.white.opacity(0.6))
                }
                .frame(width: 70, height: 70)
                .background(Circle().stroke(.green, lineWidth: 4).padding(2))
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Best run \(best) days")
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(done)").font(.system(.title, design: .rounded).weight(.bold))
                    Text("/ \(today.count) habits today").foregroundStyle(.white.opacity(0.6))
                }
                .accessibilityElement(children: .combine)
                ProgressView(value: today.isEmpty ? 0 : Double(done) / Double(today.count)).tint(.white)
                week
            }
        }
    }

    /// Mon–Sun: how much of each day's habits were kept (skips count), today outlined.
    private var week: some View {
        let cal = Calendar.current
        let start = cal.dateInterval(of: .weekOfYear, for: app.habitToday)?.start ?? app.habitToday
        return HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { offset in
                let day = cal.date(byAdding: .day, value: offset, to: start) ?? start
                let weekday = cal.component(.weekday, from: day)
                let due = app.habits.filter { $0.weekdays.contains(weekday) }
                let key = HabitDay.key(day)
                let kept = due.filter { [.done, .skipped].contains(app.habitAnswers[$0.id]?[key]) }.count
                let share = due.isEmpty ? 0 : Double(kept) / Double(due.count)
                VStack(spacing: 3) {
                    ZStack {
                        Circle().fill(.white.opacity(0.1))
                        Circle().trim(from: 0, to: share).stroke(.green, style: .init(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90))
                        if share >= 1 { Image(systemName: "checkmark").font(.caption2.weight(.bold)).foregroundStyle(.green) }
                    }
                    .frame(width: 20, height: 20)
                    Text(day.formatted(.dateTime.weekday(.narrow))).font(.caption2)
                        .foregroundStyle(cal.isDate(day, inSameDayAs: app.habitToday) ? .white : .white.opacity(0.5))
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(day.formatted(.dateTime.weekday(.wide))): \(kept) of \(due.count)")
            }
        }
    }
}

private struct MusicWidget: View {
    let track: NowPlaying
    let changed: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: "music.note").font(.title2).foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(LinearGradient(colors: [.orange, .pink, .purple], startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: .rect(cornerRadius: 12))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    WidgetLabel(widget: .music, text: track.player)
                    Text(track.title).font(.headline).lineLimit(1)
                    Text(track.artist).font(.caption).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            ProgressView(value: track.duration > 0 ? min(1, track.position / track.duration) : 0).tint(.white)
            HStack {
                Text(Duration.seconds(track.position).formatted(.time(pattern: .minuteSecond))).font(.caption.monospacedDigit())
                Spacer()
                control("backward.fill", "previous track", label: "Previous")
                control(track.playing ? "pause.fill" : "play.fill", "playpause", label: track.playing ? "Pause" : "Play", big: true)
                control("forward.fill", "next track", label: "Next")
                Spacer()
                Text("−" + Duration.seconds(max(0, track.duration - track.position)).formatted(.time(pattern: .minuteSecond)))
                    .font(.caption.monospacedDigit())
            }
            .foregroundStyle(.white.opacity(0.8))
        }
        .widgetCard()
        .background(LinearGradient(colors: [.red.opacity(0.35), .clear], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: .rect(cornerRadius: Tokens.Radius.tile, style: .continuous))
    }

    private func control(_ symbol: String, _ command: String, label: String, big: Bool = false) -> some View {
        Button { track.send(command); changed() } label: {
            Image(systemName: symbol).font(big ? .title3 : .callout)
                .foregroundStyle(big ? .black : .white)
                .frame(width: big ? 38 : 30, height: big ? 38 : 30)
                .background(big ? .white : .clear, in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }
}

private struct TodoWidget: View {
    let todo: TodoEntry
    let count: Int
    let complete: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                WidgetLabel(widget: .todo)
                Spacer()
                Text(count == 1 ? "1 open" : "\(count) open").font(.caption).foregroundStyle(.white.opacity(0.55))
            }
            Text(todo.title).font(.headline).lineLimit(2)
            if let due = todo.due {
                Text(due < .now ? "Overdue" : due.formatted(.dateTime.weekday(.abbreviated).hour().minute()))
                    .font(.caption).foregroundStyle(due < .now ? .orange : .white.opacity(0.55))
            }
            Spacer(minLength: 0)
            Button(action: complete) {
                Text("Complete").font(.callout.weight(.semibold)).frame(maxWidth: .infinity).padding(.vertical, 6)
                    .background(.white.opacity(0.12), in: .rect(cornerRadius: 10))
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("Complete \(todo.title)")
        }
        .frame(minHeight: 120, alignment: .top)
        .widgetCard()
    }
}

private struct ReminderWidget: View {
    let app: AppModel
    let todo: TodoEntry
    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { _ in
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center, spacing: 8) {
                    Text(todo.due.map(until) ?? "")
                        .font(.system(.title3, design: .rounded).weight(.bold)).monospacedDigit()
                        .padding(.horizontal, 8).padding(.vertical, 2).background(.white.opacity(0.12), in: .rect(cornerRadius: 8))
                    VStack(alignment: .leading, spacing: 0) {
                        Text("REMIND").font(.caption2.weight(.bold)).foregroundStyle(.orange)
                        Text("at \(todo.due?.formatted(date: .omitted, time: .shortened) ?? "")").font(.caption2).foregroundStyle(.white.opacity(0.6))
                    }
                }
                Text("→ \(todo.title)").font(.headline).lineLimit(2)
                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    Button { Task { await app.complete(id: todo.id) } } label: {
                        Text("Done").font(.callout.weight(.semibold)).foregroundStyle(.black).frame(maxWidth: .infinity).padding(.vertical, 6)
                            .background(.white, in: .rect(cornerRadius: 10))
                    }
                    .accessibilityLabel("Done: \(todo.title)")
                    Button { Task { await app.moveLater(id: todo.id, to: (todo.due ?? .now).addingTimeInterval(3600)) } } label: {
                        Text("In 1 hour").font(.callout.weight(.semibold)).frame(maxWidth: .infinity).padding(.vertical, 6)
                            .background(.white.opacity(0.12), in: .rect(cornerRadius: 10))
                    }
                    .accessibilityLabel("Remind me in 1 hour")
                }
                .buttonStyle(PressStyle())
            }
        }
        .frame(minHeight: 120, alignment: .top)
        .widgetCard()
    }
}
#endif
