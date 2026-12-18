// © Pexilim
#if os(macOS)
import BlinkKit
import SwiftUI

/// The Mac window: sidebar · content (ARCHITECTURE §5). Settings live in their own window (⌘,).
struct MainWindow: View {
    enum Section: String, CaseIterable, Identifiable {
        case today, inbox, calendar, notes, tasks, habits, money, waiting, activity
        var id: Self { self }

        var title: String {
            switch self {
            case .today: "Today"
            case .inbox: "Mail"
            case .calendar: "Calendar"
            case .notes: "Notes"
            case .tasks: "Tasks"
            case .habits: "Habits & Goals"
            case .money: "Money"
            case .waiting: "Needs You"
            case .activity: "Activity"
            }
        }

        /// The part of Blink this page belongs to, when it isn't for everyone (ADR-0006).
        var feature: Feature? {
            switch self {
            case .inbox: .mail
            case .money: .money
            // Needs You stays for everyone: a /meet invite waits there for its Touch ID too.
            default: nil
            }
        }

        var symbol: String {
            switch self {
            case .today: "sun.max"
            case .inbox: "envelope"
            case .calendar: "calendar"
            case .notes: "note.text"
            case .tasks: "checklist"
            case .habits: "square.grid.3x3.fill"
            case .money: "eurosign.circle"
            case .waiting: "tray"
            case .activity: "clock.arrow.circlepath"
            }
        }
    }

    /// What the sidebar shows: a fixed page or one Space.
    enum Page: Hashable {
        case section(Section), space(String)

        /// Stored as "tasks" or "space:<id>" so the window reopens where you left it.
        var key: String {
            switch self {
            case .section(let s): s.rawValue
            case .space(let id): "space:\(id)"
            }
        }

        init(key: String) {
            if key.hasPrefix("space:") { self = .space(String(key.dropFirst(6))) }
            else { self = .section(Section(rawValue: key) ?? .today) }
        }
    }

    @Environment(AppModel.self) private var model
    @AppStorage("page") private var savedPage = "today"
    @State private var page: Page?
    @State private var columns: NavigationSplitViewVisibility = .all
    @State private var newSpace = false
    @AppStorage("blinkPanel") private var showPanel = true
    @State private var searching = false
    @State private var windowSize = CGSize(width: 1120, height: 700)
    // Sidebar groups fold; each remembers whether it's open.
    @AppStorage("sidebar.open.main") private var mainOpen = true
    @AppStorage("sidebar.open.spaces") private var spacesOpen = true
    @AppStorage("sidebar.open.review") private var reviewOpen = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(Appearance.key) private var appearance = Appearance.system
    /// The first-run tour shows over the window until it's finished or skipped (Help › Show Tour brings it back).
    @AppStorage("tour.v1.done") private var tourDone = false
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        @Bindable var model = model
        // Blink's own sidebar button: the automatic one is re-inserted as a duplicate when this view is rebuilt in the
        // same window (after onboarding or signing back in), which crashes AppKit's toolbar.
        NavigationSplitView(columnVisibility: $columns) {
            List(selection: $page) {
                // Today always first, then Spaces, then everything else (ADR-0005).
                row(.today)
                if model.has(.spaces) { spacesSection }
                SwiftUI.Section("Blink", isExpanded: $mainOpen) {
                    ForEach([Section.inbox, .calendar, .tasks, .notes, .money, .habits].filter(shows), content: row)
                }
                SwiftUI.Section("Review", isExpanded: $reviewOpen) {
                    ForEach([Section.waiting, .activity].filter(shows), content: row)
                }
            }
            .sheet(isPresented: $searching) {
                SearchSheet { target, note in
                    if let note { model.focusNoteID = note }
                    page = target
                }
            }
            .sheet(isPresented: $newSpace) {
                NewSpaceSheet { page = .space($0) }
            }
            .sheet(isPresented: $model.settingsInWindow) {
                // Never bigger than the window it sits on.
                SettingsRoot()
                    .frame(width: min(720, max(480, windowSize.width - 40)), height: min(600, max(400, windowSize.height - 100)))
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { model.settingsInWindow = false } } }
            }
            .navigationSplitViewColumnWidth(min: 210, ideal: 230)
            .toolbar(removing: .sidebarToggle)
            // Settings in plain sight, not only behind ⌘,.
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: 10) {
                    UpgradeToProButton(card: true)
                    Button("Settings", systemImage: "gearshape") { model.openSettings() }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .help("Settings (⌘,)")
                        .padding(.leading, 6) // lines up with the sidebar rows above
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12).padding(.vertical, 10)
            }

        } detail: {
            detail
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if case .section = shownPage { QuickBar(page: shownPage) }
                }
                .inspector(isPresented: $showPanel) { BlinkPanel(page: shownPage) }
                .toolbar {
                    ToolbarItem(placement: .navigation) {
                        Button { columns = columns == .detailOnly ? .all : .detailOnly } label: {
                            Label("Sidebar", systemImage: "sidebar.left")
                        }
                        .keyboardShortcut("s", modifiers: [.command, .control])
                        .help("Show or hide the sidebar (⌃⌘S)")
                    }
                    ToolbarItemGroup(placement: .primaryAction) {
                    // Sync now: check in, then reload calendar, cards, notes, tasks, spaces, habits and posts.
                    Button {
                        Task {
                            await model.refresh()
                            await model.loadActivity()
                            await model.syncMail()
                        }
                    } label: {
                        // The same item while syncing, only its arrow turns: swapping it for a spinner changed the toolbar's
                        // size on every sync, and in full screen that set the toolbar and the split view re-measuring each
                        // other until AppKit gave up (NSGenericException, "Update Constraints in Window").
                        Label("Sync Now", systemImage: "arrow.clockwise")
                            .symbolEffect(.rotate, options: .repeat(.continuous), isActive: model.status == .checking)
                    }
                    .keyboardShortcut("r")
                    .disabled(model.status == .checking)
                    .help("Sync now (⌘R)")
                    Button { searching = true } label: { Label("Search", systemImage: "magnifyingglass") }
                        .keyboardShortcut("k")
                        .help("Search notes, tasks, reminders and spaces (⌘K)")
                    Button { showPanel.toggle() } label: { Label("Blink", systemImage: "sidebar.right") }
                        .keyboardShortcut("b", modifiers: [.command, .option])
                        .help("Show or hide the Blink panel (⌥⌘B)")
                    }
                }
        }
        .overlay(alignment: .bottom) { UndoToast() }
        .overlay(alignment: .bottomTrailing) { if tourDone { FeedbackCard() } }
        .sheet(isPresented: $model.feedbackOpen) { FeedbackSheet(rating: model.feedbackRating) }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { windowSize = $0 }
        .task { if !tourDone { openWindow(id: "tour") } }
        .background { pageShortcuts }
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : Tokens.Motion.content.animation, value: model.undoChip?.id)
        // One title per page: the big heading in the page; the toolbar carries the app name and sync state.
        .navigationTitle("Blink")
        .navigationSubtitle(subtitle)
        .onAppear { page = Page(key: model.openPage ?? savedPage); model.openPage = nil }
        .onChange(of: model.openPage) {
            if let key = model.openPage { page = Page(key: key); model.openPage = nil }
        }
        .onChange(of: page) { if let page { savedPage = page.key } }
        .onChange(of: appearance, initial: true) { NSApp.appearance = appearance.nsAppearance }
        .task {
            // Onboarding's last step has just synced in this launch: don't fetch everything twice in a row.
            // (lastSync survives a relaunch, so it alone can't tell; status is .checking until this launch syncs.)
            if model.status != .connected || model.lastSync.map({ Date.now.timeIntervalSince($0) > 30 }) ?? true { await model.refresh() }
            await model.loadActivity()
        }
    }

    /// A page this person has: one whose part is switched off (ADR-0006), or a Space without Spaces, opens Today.
    private func shows(_ section: Section) -> Bool { section.feature.map(model.has) ?? true }

    private var shownPage: Page {
        switch page ?? .section(.today) {
        case .section(let s) where !shows(s): .section(.today)
        case .space where !model.has(.spaces): .section(.today)
        case let other: other
        }
    }

    @ViewBuilder private var detail: some View {
            switch shownPage {
        case .section(.today): TodayView(showWaiting: { page = .section(.waiting) }, showNotes: { page = .section(.notes) })
        case .section(.inbox): InboxView()
        case .section(.calendar): CalendarListView()
        case .section(.notes): NotesView()
        case .section(.tasks): TasksView()
        case .section(.habits): HabitsGoalsView()
        case .section(.money): MoneyView()
        case .section(.waiting): WaitingView()
        case .section(.activity): ActivityView()
        case .space(let id):
            if let space = model.spaces.first(where: { $0.id == id }) {
                SpaceView(space: space, openNote: { note in
                    model.focusNoteID = note
                    // Notes opens filtered to this Space, so its other notes stay in view.
                    UserDefaults.standard.set(space.id, forKey: "notes.space")
                    page = .section(.notes)
                })
                .id(id)
            } else {
                TodayView(showWaiting: { page = .section(.waiting) }, showNotes: { page = .section(.notes) })
            }
        }
            }

    private var spacesSection: some View {
        SwiftUI.Section("Spaces", isExpanded: $spacesOpen) {
            ForEach(model.spaces) { space in spaceRow(space) }
            Button { newSpace = true } label: { Label("New Space", systemImage: "plus") }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
        }
    }

    private func spaceRow(_ space: Space) -> some View {
        Label {
            Text(space.title)
        } icon: {
            Image(systemName: space.icon).foregroundStyle(Color.system(space.color))
        }
        .tag(Page.space(space.id))
    }

    /// ⌘1 Today, ⌘2 Inbox, ⌘3 Calendar… in sidebar order, like tabs in Safari.
    private var pageShortcuts: some View {
        // Habits & Goals takes Content's place; Content (while it's still there) has no number: there are only ⌘1–⌘9,
        // and a tenth would crash (a key is one character).
        let pages = [Section.today, .inbox, .calendar, .notes, .tasks, .habits, .money, .waiting, .activity].filter(shows)
        return ZStack {
            ForEach(Array(pages.prefix(9).enumerated()), id: \.offset) { index, section in
                Button(section.title) { page = .section(section) }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
            }
        }
        .opacity(0)
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
    }

    private func row(_ s: Section) -> some View {
        Label(s.title, systemImage: s.symbol)
            .badge(s == .waiting ? model.pending.count : s == .inbox ? model.importantMail.filter { $0.status == .new }.count : 0)
            .tag(Page.section(s))
    }

    /// "Last synced" in the toolbar (§36.2); the server's address only when it can't be reached (it's in Settings).
    private var subtitle: String {
        switch model.status {
        // No "Syncing…": the subtitle sits in the toolbar, and changing its width on every sync made the full-screen
        // toolbar re-measure the window. The turning Sync arrow shows a sync is running.
        case .checking: return model.lastSync.map { "Synced \($0.formatted(.relative(presentation: .named)))" } ?? "Synced"
        case .unreachable: return model.pausedProject != nil ? "Your free server is asleep: Settings › Server"
                                                              : "Can't reach \(model.server?.config.host ?? "your server")"
        case .connected:
            guard let lastSync = model.lastSync else { return "Synced" }
            return "Synced \(lastSync.formatted(.relative(presentation: .named)))"
        }
    }
}

struct ConnectCalendarRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Your meetings and reminders show here once Calendar is connected.")
                .foregroundStyle(.secondary)
            if model.calendarAccess == .notAsked {
                Button("Connect Calendar") { Task { await model.connectCalendar() } }
            } else {
                Text("Calendar access is off. Turn it on in System Settings › Privacy & Security › Calendars and Reminders.")
                    .font(.caption)
            }
        }
    }
}

// MARK: Needs you

struct WaitingView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        DashPage("Needs You", summary: model.pending.isEmpty ? "All clear" : "\(model.pending.count) to approve") {
            if model.pending.isEmpty {
                EmptyCard(symbol: "tray", title: "Nothing needs you",
                          message: "When Blink prepares something that needs your OK, like adding a reminder, it waits here and in the notch.")
            }
            ForEach(model.pending) { action in
                DashCard {
                    CardView(action: action, count: 1, problem: action.id == model.pending.first?.id ? model.actionProblem : nil, app: model)
                }
            }
        }
        .task { await model.loadActions() }
    }
}

// MARK: Activity

/// What Blink did, newest first, by day. shortcut: no Undo for Blink's own actions here (ticking off has its chip); add it when an executor can reverse, e.g. task.add → delete.
struct ActivityView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let days = Dictionary(grouping: model.activity) { Calendar.current.startOfDay(for: $0.decidedAt ?? .distantPast) }
        DashPage("Activity", summary: "What Blink did") {
            if model.activity.isEmpty {
                EmptyCard(symbol: "clock.arrow.circlepath", title: "No activity yet",
                          message: "Everything Blink does or you approve is listed here, for example a reminder it added.")
            }
            ForEach(days.keys.sorted(by: >), id: \.self) { day in
                DashCard(activityDayTitle(day)) {
                    CardRows(items: days[day] ?? []) { ActivityRow(action: $0) }
                }
            }
        }
        .task { await model.loadActivity() }
    }

    /// Decisions without a time (made outside Blink) go under "Earlier".
    private func activityDayTitle(_ day: Date) -> String {
        if day < Date(timeIntervalSince1970: 0) { return "Earlier" }
        return Calendar.current.isDateInToday(day) ? "Today" : day.formatted(.dateTime.weekday(.wide).day().month())
    }
}

struct ActivityRow: View {
    let action: BlinkAction

    private var outcome: (word: String, symbol: String, tint: Color) {
        switch action.status {
        case "done": ("Done", "checkmark.circle.fill", .green)
        case "approved": ("Approved", "checkmark.circle", .green)
        case "declined": ("Dismissed", "xmark.circle", .secondary)
        case "failed": ("Didn't work", "exclamationmark.triangle", .orange)
        case "expired": ("Expired", "clock", .secondary)
        case "undone": ("Undone", "arrow.uturn.backward.circle", .secondary)
        default: (action.status?.capitalized ?? "", "circle", .secondary)
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: outcome.symbol).foregroundStyle(outcome.tint)
                .accessibilityLabel(outcome.word)
            VStack(alignment: .leading, spacing: 2) {
                Text(action.historyTitle).lineLimit(1)
                if let at = action.decidedAt {
                    Text(at, format: .relative(presentation: .named)).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
#endif
