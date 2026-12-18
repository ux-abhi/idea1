// © Pexilim
#if os(macOS)
import BlinkKit
import SwiftUI

/// The Today tab's widgets (design: Widgets for the notch), laid out as a bento grid that fits without scrolling.
/// One family: same corner, same label row. A widget with nothing to show stays out of the way. The habit summary
/// lives at the top of the Habits tab instead.
enum NotchWidget: String, CaseIterable, Identifiable {
    case meeting, weather, music, reminder, todo, mac
    var id: Self { self }
    /// Weather is Blink for Users only: the owner's Blink has no WeatherKit entitlement.
    static var allCases: [NotchWidget] {
        AppModel.isNotchEdition ? [.meeting, .weather, .music, .reminder, .todo, .mac] : [.meeting, .music, .reminder, .todo, .mac]
    }
    var title: String {
        switch self {
        case .meeting: "Next meeting"
        case .weather: "Weather"
        case .music: "Music"
        case .todo: "Next to-do"
        case .reminder: "Next reminder"
        case .mac: "This Mac"
        }
    }
    var icon: String {
        switch self {
        case .meeting: "video.fill"
        case .weather: "cloud.sun.fill"
        case .music: "music.note"
        case .todo: "checkmark.square.fill"
        case .reminder: "bell.fill"
        case .mac: "cpu"
        }
    }
    var tint: Color {
        switch self {
        case .meeting: .green
        case .weather: .cyan
        case .music: .pink
        case .todo: .orange
        case .reminder: .orange
        case .mac: .indigo
        }
    }
    /// Half-width tiles; the meeting and the Mac strip take a whole row.
    var isSmall: Bool { self == .weather || self == .music || self == .todo || self == .reminder }

    /// Settings › Widgets: the shown ones in order, as "meeting,habits,…"; unknown names are ignored.
    static let key = "notch.widgets"
    static let defaultRaw = allCases.map(\.rawValue).joined(separator: ",")
    static func shown(_ raw: String) -> [NotchWidget] {
        var seen = Set<NotchWidget>()
        return raw.split(separator: ",").compactMap { NotchWidget(rawValue: String($0)) }.filter { seen.insert($0).inserted }
    }

    /// One row of the bento grid: a whole row, two side by side, or one tall tile beside two stacked.
    enum Row: Hashable {
        case wide(NotchWidget)
        case pair(NotchWidget, NotchWidget)
        case tall(NotchWidget, NotchWidget, NotchWidget)
    }

    /// Small widgets next to each other fill the grid: three make a tall tile and two stacked, two sit side by side,
    /// one alone takes the row.
    static func rows(_ widgets: [NotchWidget]) -> [Row] {
        var rows: [Row] = []
        var small: [NotchWidget] = []
        func flush() {
            while !small.isEmpty {
                switch small.count {
                case 1: rows.append(.wide(small[0])); small.removeFirst()
                case 2, 4: rows.append(.pair(small[0], small[1])); small.removeFirst(2)
                default: rows.append(.tall(small[0], small[1], small[2])); small.removeFirst(3)
                }
            }
        }
        for widget in widgets {
            if widget.isSmall { small.append(widget) } else { flush(); rows.append(.wide(widget)) }
        }
        flush()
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
    @State private var music = NowPlaying.State.nothing

    private var nextMeeting: AgendaEvent? {
        app.agenda.events.first { !$0.allDay && $0.end > .now && Calendar.current.isDateInToday($0.start) }
    }
    private var nextReminder: TodoEntry? {
        app.todos.first { $0.timed && ($0.due.map { $0 > .now && Calendar.current.isDateInToday($0) } ?? false) }
    }

    /// The first to-do that isn't already in the reminder widget, so the same thing never shows twice.
    private var nextTodo: TodoEntry? {
        let shownAsReminder = NotchWidget.shown(raw).contains(.reminder) ? nextReminder?.id : nil
        return app.todos.first { $0.id != shownAsReminder }
    }

    /// Only widgets that have something to show.
    private var visible: [NotchWidget] {
        NotchWidget.shown(raw).filter { widget in
            switch widget {
            case .meeting: nextMeeting != nil
            case .mac, .weather: true
            case .music: true // always, with what the player is doing
            case .todo: nextTodo != nil
            case .reminder: nextReminder != nil
            }
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            if visible.isEmpty {
                Text("Nothing on right now. Turn on more widgets in Settings › Widgets.")
                    .font(.callout).foregroundStyle(.white.opacity(0.5)).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
            }
            ForEach(NotchWidget.rows(visible), id: \.self) { row in
                switch row {
                case .wide(let one): widget(one)
                case .pair(let a, let b):
                    HStack(spacing: 8) { widget(a).frame(maxHeight: .infinity); widget(b).frame(maxHeight: .infinity) }
                        .fixedSize(horizontal: false, vertical: true)
                case .tall(let a, let b, let c):
                    HStack(spacing: 8) {
                        widget(a).frame(maxHeight: .infinity)
                        VStack(spacing: 8) { widget(b); widget(c) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .task {
            guard NotchWidget.shown(raw).contains(.music) else { return }
            while !Task.isCancelled {
                music = await NowPlaying.current()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }


    @ViewBuilder
    private func widget(_ widget: NotchWidget) -> some View {
        switch widget {
        case .meeting: if let nextMeeting { MeetingWidget(event: nextMeeting) }
        case .music: MusicWidget(state: music) { music = await NowPlaying.current() }
        case .todo: if let first = nextTodo { TodoWidget(todo: first, count: app.todos.count) { Task { await app.complete(id: first.id) } } }
        case .reminder: if let nextReminder { ReminderWidget(app: app, todo: nextReminder) }
        case .weather: WeatherWidget()
        case .mac: MacHealthCard().widgetCard()
        }
    }
}

/// Settings › Widgets: each widget as it looks in the notch, with made-up content (the weather is real).
struct NotchWidgetPreview: View {
    @Environment(AppModel.self) private var app
    let widget: NotchWidget

    var body: some View {
        Group {
            switch widget {
            case .meeting:
                MeetingWidget(event: AgendaEvent(extID: "preview", source: "google", title: "Design review", start: .now + 1440,
                                                 end: .now + 3240, attendees: ["Sara", "Max"], accepted: 1))
            case .weather: WeatherWidget()
            case .music:
                MusicWidget(state: .track(NowPlaying(player: "Music", bundleID: "com.apple.Music", title: "Your song",
                                                     artist: "The artist", position: 70, duration: 210, playing: true))) {}
            case .reminder: ReminderWidget(app: app, todo: TodoEntry(id: "preview", title: "Water the plants", due: .now + 2700, timed: true))
            case .todo: TodoWidget(todo: TodoEntry(id: "preview", title: "Call mum", due: nil, timed: false), count: 4) {}
            case .mac: MacHealthCard().widgetCard()
            }
        }
        .allowsHitTesting(widget == .weather) // a preview: its buttons do nothing, except the weather's own
        .padding(8)
        .background(.black, in: .rect(cornerRadius: Tokens.Radius.tile + 8, style: .continuous))
        .environment(\.colorScheme, .dark)
        .foregroundStyle(.white)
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
        padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(.white.opacity(0.07), in: .rect(cornerRadius: Tokens.Radius.tile, style: .continuous))
    }
}

private func until(_ date: Date) -> String {
    let minutes = max(0, Int(date.timeIntervalSinceNow / 60))
    if minutes == 0 { return "now" }
    return minutes < 60 ? "\(minutes) min" : "\(minutes / 60) h \(minutes % 60)"
}

// MARK: - Widgets

/// The next meeting, as planned on the widget board: when and where, a big title, the countdown, who's coming, and a
/// three-part bar (invite sent, who accepted, how close it is). Without guests only the countdown bar shows.
private struct MeetingWidget: View {
    let event: AgendaEvent
    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { _ in
            let now = Date.now
            let started = event.start <= now
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    WidgetLabel(widget: .meeting, text: "\(isMeet ? "Google Meet · " : "")\(event.start.formatted(date: .omitted, time: .shortened)) – \(event.end.formatted(date: .omitted, time: .shortened))")
                    Spacer()
                    if let url = event.url {
                        Button("Join") { NSWorkspace.shared.open(url) }
                            .buttonStyle(PressStyle()).font(.callout.weight(.semibold))
                            .padding(.horizontal, 14).padding(.vertical, 4).background(.blue, in: .capsule)
                    }
                }
                Text(event.title).font(.title2.weight(.bold)).lineLimit(1)
                HStack(spacing: 10) {
                    Text(started ? "Now" : until(event.start))
                        .font(.title3.weight(.bold)).monospacedDigit().foregroundStyle(.black)
                        .padding(.horizontal, 10).padding(.vertical, 3).background(.white, in: .rect(cornerRadius: 10))
                    if !event.attendees.isEmpty {
                        HStack(spacing: -6) {
                            ForEach(Array(event.attendees.prefix(3).enumerated()), id: \.offset) { _, name in
                                Text(String(name.prefix(1)).uppercased())
                                    .font(.caption.weight(.bold)).foregroundStyle(.white)
                                    .frame(width: 24, height: 24)
                                    .background(Self.tint(for: name), in: .circle)
                                    .overlay(Circle().strokeBorder(.black, lineWidth: 1.5))
                            }
                        }
                        .accessibilityHidden(true)
                        Text(guests).font(.caption).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                bar(now: now)
            }
            .accessibilityElement(children: .combine)
        }
        .widgetCard()
    }

    private var isMeet: Bool { event.url?.host()?.contains("meet.google") == true }

    private var guests: String {
        let names = event.attendees.map { $0.split(separator: " ").first.map(String.init) ?? $0 }
        return names.prefix(2).joined(separator: ", ") + (names.count > 2 ? " +\(names.count - 2)" : "") + " and you"
    }

    /// Invite sent · N of M accepted · Starts in X. The last part fills over the hour before the start.
    private func bar(now: Date) -> some View {
        let soon = min(1, max(0, 1 - event.start.timeIntervalSince(now) / 3600))
        let starts = event.start <= now ? "Started" : until(event.start) == "now" ? "Starts now" : "Starts in \(until(event.start))"
        var parts: [(fill: Double, label: String)] = []
        if !event.attendees.isEmpty {
            parts.append((1, "Invite sent"))
            if let accepted = event.accepted {
                parts.append((Double(accepted) / Double(event.attendees.count), "\(accepted) of \(event.attendees.count) accepted"))
            }
        }
        parts.append((soon, starts))
        return VStack(spacing: 6) {
            HStack(spacing: 4) {
                ForEach(parts.indices, id: \.self) { k in
                    Capsule().fill(.white.opacity(0.15)).frame(height: 4)
                        .overlay(alignment: .leading) {
                            GeometryReader { g in Capsule().fill(.green).frame(width: g.size.width * parts[k].fill) }
                        }
                }
            }
            HStack {
                ForEach(parts.indices, id: \.self) { k in
                    Text(parts[k].label).font(.caption2).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: k == 0 ? .leading : k == parts.count - 1 ? .trailing : .center)
                }
            }
        }
    }

    /// A steady colour per person, so Sara is always the same colour.
    static func tint(for name: String) -> Color {
        let palette: [Color] = [.orange, .blue, .teal, .pink, .green, .indigo]
        return palette[Int(name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }) % palette.count]
    }
}

private struct MusicWidget: View {
    let state: NowPlaying.State
    let changed: () async -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "music.note")
                    .font(.headline).foregroundStyle(.white.opacity(track == nil ? 0.5 : 1))
                    .frame(width: 40, height: 40)
                    .background(artwork, in: .rect(cornerRadius: 10))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.headline).lineLimit(1)
                    Text(detail).font(.caption).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            controls
        }
        .widgetCard()
        .background(track == nil ? AnyShapeStyle(.clear)
                                  : AnyShapeStyle(LinearGradient(colors: [.red.opacity(0.35), .clear], startPoint: .topLeading, endPoint: .bottomTrailing)),
                    in: .rect(cornerRadius: Tokens.Radius.tile, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Music: \(title), \(detail)")
    }

    private var track: NowPlaying? { if case .track(let track) = state { track } else { nil } }
    private var playing: Bool { track?.playing ?? false }
    private var artwork: AnyShapeStyle {
        track == nil ? AnyShapeStyle(.white.opacity(0.1))
                     : AnyShapeStyle(LinearGradient(colors: [.orange, .pink, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
    }

    private var title: String {
        switch state {
        case .track(let track): track.title
        case .notAllowed: "Can't see the music"
        case .idle, .nothing: "Nothing playing"
        }
    }

    private var detail: String {
        switch state {
        case .track(let track): track.playing ? track.artist : "\(track.artist) · paused"
        case .notAllowed(let player): "Allow Blink to see \(player)"
        case .idle(let player, _): "\(player) is open"
        case .nothing: "Music and Spotify show here"
        }
    }

    @ViewBuilder
    private var controls: some View {
        switch state {
        case .track(let track):
            // A streamed song often has no length in Music: then just the controls, no bar or times.
            let known = track.duration > 0
            if known { ProgressView(value: min(1, track.position / track.duration)).tint(.white) }
            HStack {
                if known { Text(Duration.seconds(track.position).formatted(.time(pattern: .minuteSecond))).font(.caption2.monospacedDigit()) }
                Spacer()
                control("backward.fill", "previous track", to: track.bundleID, label: "Previous")
                control(track.playing ? "pause.fill" : "play.fill", "playpause", to: track.bundleID, label: track.playing ? "Pause" : "Play", big: true)
                control("forward.fill", "next track", to: track.bundleID, label: "Next")
                Spacer()
                if known {
                    Text("−" + Duration.seconds(max(0, track.duration - track.position)).formatted(.time(pattern: .minuteSecond)))
                        .font(.caption2.monospacedDigit())
                }
            }
            .foregroundStyle(.white.opacity(0.8))
        case .idle(_, let bundleID):
            HStack { Spacer(); control("play.fill", "play", to: bundleID, label: "Play", big: true); Spacer() }
        case .notAllowed:
            pill("Allow") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") { NSWorkspace.shared.open(url) }
            }
        case .nothing:
            pill("Open Music") {
                if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Music") {
                    NSWorkspace.shared.openApplication(at: url, configuration: .init())
                }
            }
        }
    }

    private func pill(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.callout.weight(.semibold)).frame(maxWidth: .infinity).padding(.vertical, 6)
                .background(.white.opacity(0.12), in: .rect(cornerRadius: 10))
        }
        .buttonStyle(PressStyle())
    }

    private func control(_ symbol: String, _ command: String, to bundleID: String, label: String, big: Bool = false) -> some View {
        Button { Task { await NowPlaying.send(command, to: bundleID); await changed() } } label: {
            Image(systemName: symbol).font(big ? .callout : .caption)
                .foregroundStyle(big ? .black : .white)
                .frame(width: big ? 30 : 24, height: big ? 30 : 24)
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
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    WidgetLabel(widget: .todo)
                    Spacer()
                    Text("\(count) open").font(.caption2).foregroundStyle(.white.opacity(0.5))
                }
                Text(todo.title).font(.callout.weight(.semibold)).lineLimit(1)
                if let due = todo.due {
                    Text(due < .now ? "Overdue" : due.formatted(.dateTime.weekday(.abbreviated).hour().minute()))
                        .font(.caption2).foregroundStyle(due < .now ? .orange : .white.opacity(0.55))
                }
            }
            Button(action: complete) {
                Image(systemName: "checkmark").font(.callout.weight(.bold)).frame(width: 30, height: 30)
                    .background(.white.opacity(0.14), in: .circle)
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("Complete \(todo.title)")
        }
        .widgetCard()
    }
}

private struct ReminderWidget: View {
    let app: AppModel
    let todo: TodoEntry
    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { _ in
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("REMIND").font(.caption2.weight(.bold)).foregroundStyle(.orange)
                        Text("\(todo.due.map { let left = until($0); return left == "now" ? left : "in \(left)" } ?? "") · \(todo.due?.formatted(date: .omitted, time: .shortened) ?? "")")
                            .font(.caption2).foregroundStyle(.white.opacity(0.6))
                    }
                    Text(todo.title).font(.callout.weight(.semibold)).lineLimit(1)
                }
                Spacer(minLength: 0)
                Button { Task { await app.moveLater(id: todo.id, to: (todo.due ?? .now).addingTimeInterval(3600)) } } label: {
                    Text("1 h").font(.caption.weight(.semibold)).frame(width: 30, height: 30).background(.white.opacity(0.14), in: .circle)
                }
                .accessibilityLabel("Remind me in 1 hour")
                Button { Task { await app.complete(id: todo.id) } } label: {
                    Image(systemName: "checkmark").font(.callout.weight(.bold)).foregroundStyle(.black)
                        .frame(width: 30, height: 30).background(.white, in: .circle)
                }
                .accessibilityLabel("Done: \(todo.title)")
            }
            .buttonStyle(PressStyle())
        }
        .widgetCard()
    }
}
#endif
