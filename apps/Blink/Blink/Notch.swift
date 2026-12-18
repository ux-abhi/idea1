// © Pexilim
#if os(macOS)
import AppKit
import Carbon.HIToolbox
import BlinkKit
import SwiftUI
import UniformTypeIdentifiers

/// The notch's three levels (ARCHITECTURE §5) and what they show.
@Observable
final class NotchModel {
    enum Level { case rest, peek, open }

    /// Whether the open notch shows the day with its approval card; ⌘⏎ approves only then.
    func showsCard(_ app: AppModel) -> Bool {
        if meeting { return false }
        // Clicked open with nothing typed yet: the day, with the box below ready for a question or "remind me to…".
        if chatting { return (app.chat.isEmpty || dayFirst) && input.isEmpty && !app.thinking }
        return !clipboarding && !searching && app.timer == nil && app.finishedTimer == nil && !(evening || app.eveningDue)
    }

    var level = Level.rest
    var mood = Mood.idle
    /// The pointer is over the notch: a soft blue glow rises from its bottom edge, like the app icon.
    var hovering = false
    /// The hardware notch, measured from the screen.
    var notchSize = CGSize(width: 200, height: 32)
    /// The glance content's measured height; the open shape fits it.
    var glanceHeight: CGFloat = 60
    // The notch edition opens wider and taller for its tabs (ADR-0007 §2).
    static let openWidth: CGFloat = AppModel.isNotchEdition ? 560 : 420
    static let chatWidth: CGFloat = AppModel.isNotchEdition ? 560 : 500
    /// The chat's input splits off below the notch as its own bubble.
    /// Wider than the goo's merge distance, so at rest the bubble sits cleanly apart from the notch.
    static let inputGap: CGFloat = 22
    static let inputHeight: CGFloat = 46
    var inputOut: Bool { level == .open && chatting }
    /// The tallest the open shape can get; the panel is sized for it.
    static let maxGlanceHeight: CGFloat = AppModel.isNotchEdition ? 340 : 210
    /// The morning brief is showing.
    var briefing = false
    /// The open notch shows the chat (⌃⌥Space) instead of the glance.
    var chatting = false
    /// Clicked open: the day shows above the ask box even when there's an earlier chat; asking something brings it back.
    var dayFirst = false
    /// The evening nudge is showing ("Plan tomorrow?").
    var evening = false
    /// The open notch shows the clipboard history (⌃⌥V).
    var clipboarding = false
    /// The open notch shows search (⌃⌥K): notes, tasks, reminders and (with Pro) spaces.
    var searching = false
    /// The open notch shows the /meet invite card.
    var meeting = false
    /// What's typed in the chat bubble; the panel above previews a "/" command from it.
    var input = ""
    /// A one-line announcement for the peek (e.g. important mail), instead of the day's status line.
    var peekNote: String?
    /// The peek while something is dragged over the notch (notch edition).
    static let dropPrompt = "Drop to keep in Pocket"
    /// Lines a peek note needs at the wide peek (about 55 characters each), up to 3.
    // shortcut: counts characters instead of measuring the text; measure it if notes in other scripts wrap badly.
    var peekLines: Int { min(3, max(1, Int((Double(peekNote?.count ?? 0) / 55).rounded(.up)))) }
    /// After the evening check-in the eyes stay Sleepy until the owner's wake time.
    var sleepyUntil: Date?

    /// Ears beside the camera stay slim at rest so long app menus are never covered (§36.2).
    static let ear: CGFloat = 24
    /// While a timer runs the ears widen so the right one can show the countdown.
    static let timerEar: CGFloat = 58
    var timerShown = false
    var earWidth: CGFloat { timerShown ? Self.timerEar : Self.ear }
    /// Taking notes or dictating: at rest the notch keeps a strip below the camera (`NotesStrip`), so it's never only
    /// in the dark.
    var notesShown = false
    static let notesStrip: CGFloat = 30

    func size(for level: Level) -> CGSize {
        let ears = CGSize(width: notchSize.width + 2 * earWidth, height: notchSize.height)
        let rest = notesShown ? CGSize(width: max(ears.width, 280), height: ears.height + 8 + Self.notesStrip) : ears
        switch level {
        case .rest: return rest
        case .peek:
            let long = (peekNote?.count ?? 0) > 38
            return CGSize(width: max(rest.width, long ? 480 : 320),
                          height: max(rest.height, ears.height + 36 + CGFloat(long ? peekLines - 1 : 0) * 18))
        // Eyes row, 8 pt gap, the measured content, 20 pt to breathe at the bottom.
        case .open: return CGSize(width: max(rest.width, chatting || searching || meeting ? Self.chatWidth : Self.openWidth),
                                  height: ears.height + 8 + min(glanceHeight, Self.maxGlanceHeight) + 20)
        }
    }
}

/// Borderless, transparent, non-activating; key only after a click on the notch (§36.1).
final class NotchPanel: NSPanel {
    var allowsKey = false
    override var canBecomeKey: Bool { allowsKey }
}

/// A click on the notch should act even though the panel isn't key.
final class NotchHostingView: NSHostingView<NotchView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Owns the notch panel: placement, hover, open and close.
final class NotchController {
    private let model = NotchModel()
    private let app: AppModel
    private let clipboard: ClipboardStore
    private var panel: NotchPanel?
    private var monitors: [Any] = []
    /// Esc while dictating or listening for a command: a hotkey only for that time, so it works without the
    /// press-twice option (which needs Accessibility) and doesn't take Esc from other apps otherwise.
    private var escape: GlobalHotkey?
    private var hoverTask: Task<Void, Never>?
    private var leaveTask: Task<Void, Never>?
    private var previousApp: NSRunningApplication?
    /// Each cue speaks once per event (§7: one reaction per event, never nags).
    private var spoken: [AgendaEvent.ID: Set<String>] = [:]
    private var cueWake: Task<Void, Never>?
    private var autoClose: Task<Void, Never>?
    private var autoPeeking = false
    private var autoOpened = false
    private var hotkeys: [GlobalHotkey] = []
    private var fnMonitor: FnMonitor?
    private var observers: [Any] = []
    private var eveningShown: String? // habit day the evening nudge last appeared
    private var spendNudgeShown: String? // day the "anything I missed?" money nudge last appeared
    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    init(app: AppModel, clipboard: ClipboardStore) {
        self.app = app
        self.clipboard = clipboard
        place()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.place() }
        }
        let moved: (NSEvent) -> Void = { [weak self] _ in self?.pointerMoved() }
        monitors = [
            NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved, handler: moved),
            NSEvent.addLocalMonitorForEvents(matching: .mouseMoved) { moved($0); return $0 },
            // A drag sends no mouse-moved: the notch must still notice it to take a drop (notch edition only).
            NSEvent.addGlobalMonitorForEvents(matching: AppModel.isNotchEdition ? .leftMouseDragged : []) { moved($0) },
            NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                // Not while Touch ID or the server works on a meeting: its sheet's buttons count as "outside".
                if self?.model.level == .open, self?.app.creatingMeet == false { self?.close() }
            },
            // Blink for Users: the same for Blink's own other windows (Settings, onboarding), which the global monitor never sees. Not the
            // notch's popovers (habit calendar, icon picker): they are its child windows.
            NSEvent.addLocalMonitorForEvents(matching: AppModel.isNotchEdition ? [.leftMouseDown, .rightMouseDown] : []) { [weak self] event in
                guard let self, self.model.level == .open, !self.app.creatingMeet, let window = event.window else { return event }
                let ownsIt = window === self.panel || window.parent === self.panel
                    || String(describing: type(of: window)).contains("Popover")
                if !ownsIt { self.close() }
                return event
            },
            NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                // Only keys typed in the notch itself: ⌘⏎ in another Blink window must never approve a real card.
                guard let self, self.model.level == .open, event.window === self.panel else { return event }
                if event.keyCode == 53 { // Esc
                    self.close()
                    return nil
                }
                // ⌘⏎ approves; never a bare ⏎ (§36.2).
                // Not on the /meet card, where ⌘⏎ is Create & Invite.
                // Only when the card is on screen: never from the clipboard, search, timer or evening views.
                if event.keyCode == 36, event.modifierFlags.contains(.command), !AppModel.isNotchEdition, !self.app.locked, self.model.showsCard(self.app),
                   let first = self.app.pending.first {
                    Task { await self.app.approve(first) }
                    return nil
                }
                return event
            },
        ].compactMap { $0 }

        // Re-plan the cues whenever the agenda changes; sleep until the next cue in between.
        Task { [weak self] in
            guard let app = self?.app else { return }
            // Calendar, reminders, tasks and dated cards all feed the cues.
            for await _ in Observations({ (app.agenda, app.items, app.datedCards) }) { self?.scheduleCues() }
        }
        // The owner can let screenshots and recordings show the notch (for a demo); hidden otherwise.
        Task { [weak self] in
            guard let app = self?.app else { return }
            for await shown in Observations({ app.notchInRecordings }) { self?.panel?.sharingType = shown ? .readOnly : .none }
        }
        // Locking closes the notch, so nothing shows past "Blink is locked". Unlocking brings what waited: the morning
        // brief and finished-job notices.
        Task { [weak self] in
            guard let app = self?.app else { return }
            for await locked in Observations({ app.locked }) {
                if locked {
                    if self?.model.level == .open { self?.close() }
                } else {
                    self?.morningBriefIfFirstToday()
                    self?.showNotices()
                }
            }
        }
        registerShortcuts()
        // Changed in Settings › Shortcuts: register again. While one is being recorded, none fire.
        observers = [
            NotificationCenter.default.addObserver(forName: BlinkShortcut.changed, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.registerShortcuts() }
            },
            NotificationCenter.default.addObserver(forName: BlinkShortcut.pausing, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.hotkeys = [] }
            },
        ]

        // Thinking while Claude works, then Done for 2 s (§7).
        Task { [weak self] in
            guard let app = self?.app else { return }
            for await thinking in Observations({ app.thinking }) {
                guard let self else { return }
                if thinking {
                    self.model.mood = .thinking
                } else if self.model.mood == .thinking {
                    self.model.mood = .done
                    try? await Task.sleep(for: .seconds(Tokens.Hold.done))
                    if self.model.mood == .done { self.evaluateCue() }
                }
            }
        }

        // Something ticked off (here or in the window): Done ∩∩ for a moment, then back to what's next.
        Task { [weak self] in
            guard let app = self?.app else { return }
            for await chip in Observations({ app.undoChip?.id }) where chip != nil {
                guard let self else { return }
                guard self.model.mood != .thinking else { continue }
                if self.model.level != .rest { app.play(.done, enabledBy: AppModel.notchSoundKey) }
                self.model.mood = .done
                try? await Task.sleep(for: .seconds(Tokens.Hold.done))
                if self.model.mood == .done { self.evaluateCue() }
            }
        }

        // Timer running: widen the ears for the countdown. Timer ended: open with Done eyes (the chime already played).
        Task { [weak self] in
            guard let app = self?.app else { return }
            for await running in Observations({ app.timer != nil }) {
                guard let self else { return }
                withAnimation(self.reduceMotion ? nil : Tokens.Motion.peek.animation) { self.model.timerShown = running }
            }
        }
        // Taking notes or dictating: the notch hangs a slim strip below the camera with the time and its buttons.
        Task { [weak self] in
            guard let app = self?.app else { return }
            for await running in Observations({ app.noteTaker.isRunning || app.dictation.isListening || app.dictation.isWriting }) {
                guard let self else { return }
                withAnimation(self.reduceMotion ? nil : Tokens.Motion.peek.animation) { self.model.notesShown = running }
                self.pointerMoved() // the shape grew or shrank under the pointer
            }
        }
        Task { [weak self] in
            guard let app = self?.app else { return }
            for await listening in Observations({ app.dictation.isListening }) {
                guard let self else { return }
                self.escape = listening ? GlobalHotkey(id: 99, combo: KeyCombo(keyCode: UInt32(kVK_Escape), modifiers: 0, key: "Esc")) {
                    Task { await app.cancelDictation() }
                } : nil
            }
        }
        Task { [weak self] in
            guard let app = self?.app else { return }
            var seen = app.timersEnded
            for await count in Observations({ app.timersEnded }) where count != seen {
                seen = count
                guard let self else { return }
                self.model.mood = .done
                if self.model.level != .open { self.show(.open, closingAfter: 60, tab: .timer) }
                AccessibilityNotification.Announcement("\(app.finishedTimer?.label ?? "Timer") done").post()
                try? await Task.sleep(for: .seconds(Tokens.Hold.done))
                self.evaluateCue()
            }
        }

        // Evening check-in finished: Sleepy until the wake time that ends this habit day (§7, §9.4).
        Task { [weak self] in
            guard let app = self?.app else { return }
            var seen = app.eveningsDone
            for await count in Observations({ app.eveningsDone }) where count != seen {
                seen = count
                guard let self else { return }
                let cal = Calendar.current
                let nextDay = cal.date(byAdding: .day, value: 1, to: app.habitToday) ?? .now
                self.model.sleepyUntil = cal.date(bySettingHour: app.wake.hour, minute: app.wake.minute, second: 0, of: nextDay)
                self.model.evening = false
                if self.model.level != .rest { self.close() }
                self.scheduleCues()
            }
        }

        // Important mail (P1, §8): the eyes go Important and the notch peeks with who and why, once per message.
        Task { [weak self] in
            guard let app = self?.app else { return }
            var announced = Set(app.importantMail.map(\.id))
            for await fresh in Observations({ app.importantMail.filter { $0.status == .new }.map(\.id) }) {
                guard let self else { return }
                let new = fresh.filter { !announced.contains($0) }
                announced.formUnion(fresh)
                guard let first = new.first, let message = app.importantMail.first(where: { $0.id == first }),
                      self.model.level == .rest else { continue }
                self.model.mood = .important
                self.model.peekNote = new.count == 1 ? "\(message.sender): \(message.reason.isEmpty ? message.subject : message.reason)"
                                                     : "\(new.count) important emails"
                self.show(.peek, closingAfter: 8)
                try? await Task.sleep(for: .seconds(8))
                self.model.peekNote = nil
                if self.model.mood == .important { self.evaluateCue() }
            }
        }

        // Background work finished (ideas, drafts, week plan, page read): say so in the notch, so the owner needn't
        // open the window. If the notch is open right then, results wait and peek one by one as soon as it closes.
        Task { [weak self] in
            guard let app = self?.app else { return }
            for await notice in Observations({ app.notice }) {
                guard let self, let notice else { continue }
                self.notices.append(notice)
                self.showNotices()
            }
        }

        // The on-device model prepared a meeting: show its /meet card in the open notch.
        Task { [weak self] in
            guard let app = self?.app else { return }
            for await draft in Observations({ app.meetDraft }) {
                guard let self else { return }
                guard draft != nil, !self.model.meeting else { continue }
                self.model.chatting = false
                self.model.meeting = true
                if self.model.level != .open { self.open() }
            }
        }

        // 7 / 30 / 100-day habit streaks: Celebrate for 3 s, then back to whatever the cues say (§7).
        Task { [weak self] in
            guard let app = self?.app else { return }
            var seen = app.celebrations
            for await count in Observations({ app.celebrations }) where count != seen {
                seen = count
                self?.model.mood = .celebrate
                try? await Task.sleep(for: .seconds(Tokens.Hold.celebrate))
                self?.evaluateCue()
            }
        }
        // Started at login: the first unlock already happened, so the brief comes now (once a day, like on unlock). Only in
        // the morning: Blink opened at 15:00 (an update, a restart) shouldn't say good morning.
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(3)) // let the window and the calendar settle first
            guard Calendar.current.component(.hour, from: .now) < 12 else { return }
            self?.morningBriefIfFirstToday()
        }
        DistributedNotificationCenter.default().addObserver(forName: .init("com.apple.screenIsLocked"),
                                                            object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.app.screenAway(); self?.close() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willSleepNotification,
                                                          object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.app.screenAway(); self?.close() }
        }
        DistributedNotificationCenter.default().addObserver(forName: .init("com.apple.screenIsUnlocked"),
                                                            object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.app.screenBack(); self?.morningBriefIfFirstToday() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification,
                                                          object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                _ = Task { await self?.app.reloadAgenda(); self?.scheduleCues() }
            }
        }
    }

    // MARK: Speaking first

    /// Once a day from 10:00: how many emails wait for a reply (opening the notch lists them, with Review).
    private func replyDigest() {
        let shown = UserDefaults.standard.string(forKey: "replyDigestShown")
        let waiting = app.awaitingReply.count
        guard ReplyDigest.due(now: .now, shownOn: shown, waiting: waiting), !model.briefing else { return }
        UserDefaults.standard.set(HabitDay.key(.now), forKey: "replyDigestShown")
        let text = ReplyDigest.text(waiting)
        model.mood = .headsUp
        model.peekNote = text
        show(.peek, closingAfter: 8)
        AccessibilityNotification.Announcement(text).post()
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            if self?.model.peekNote == text { self?.model.peekNote = nil }
            self?.evaluateCue()
        }
    }

    /// The money nudge comes this long before the evening check-in (20:45 with the default 21:30, §21).
    private static let spendLead: TimeInterval = 45 * 60

    /// Once a day, in the 45 minutes before the evening check-in, if the owner keeps track of money: what was already
    /// caught today (Apple Pay, receipts, typed), and a reminder that /spent adds the rest.
    private func spendNudge(day: String) {
        let opens = EveningCheck.opens(now: .now, evening: app.evening, wake: app.wake)
        let usesMoney = app.has(.money) && (!app.accounts.isEmpty || !app.captureTokens.isEmpty || !app.spends.isEmpty)
        guard usesMoney, spendNudgeShown != day, Date.now >= opens.addingTimeInterval(-Self.spendLead), Date.now < opens else { return }
        // Apple Pay taps and receipts since the last sync are on the server: fetch them before saying what's caught.
        // Marked shown only once it really shows, so a peek or an open notch at that moment just delays it.
        Task { [weak self] in
            await self?.app.loadMoney()
            self?.showSpendNudge(day: day)
        }
    }

    private func showSpendNudge(day: String) {
        guard model.level == .rest, spendNudgeShown != day else { return }
        spendNudgeShown = day
        // The habit day, like the once-a-day guard: past midnight, "today" is still the evening before.
        let today = app.spends.filter { $0.spentOn == day }
        let total = today.reduce(Decimal.zero) { $0 + $1.amount }
        let text = today.isEmpty
            ? "Spent anything today? Type /spent 8 lunch"
            : "Today \(total.formatted(.currency(code: MoneyMath.currency))): \(today.prefix(3).map(\.note).joined(separator: ", ")). Missed any? /spent"
        model.mood = .headsUp
        model.peekNote = text
        show(.peek, closingAfter: 10)
        AccessibilityNotification.Announcement(text).post()
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            if self?.model.peekNote == text { self?.model.peekNote = nil }
            self?.evaluateCue() // back to the eyes the hour calls for
        }
    }

    private func scheduleCues() {
        cueWake?.cancel()
        // Done meetings count as known, so Undo right after Done doesn't announce the meeting again.
        // Due items are spoken as "<id>@<due>" (MeetingCue.id), so keep those keys, not the plain ids.
        let ids = Set(app.agenda.events.map(\.id) + app.doneMeetings
                      + app.agenda.dueItems(adding: app.dueTasks).map { "\($0.id)@\(Int($0.due.timeIntervalSince1970))" })
        spoken = spoken.filter { ids.contains($0.key) } // forget meetings that are gone
        evaluateCue()
        let eveningOpens = EveningCheck.opens(now: .now, evening: app.evening, wake: app.wake)
        let spendAt = eveningOpens.addingTimeInterval(-Self.spendLead)
        let candidates = [app.agenda.nextCueChange(after: .now, tasks: app.dueTasks),
                          eveningOpens > .now ? eveningOpens : nil, spendAt > .now ? spendAt : nil,
                          ReplyDigest.nextTime(after: .now), model.sleepyUntil].compactMap { $0 }
        guard let next = candidates.min() else { return }
        cueWake = Task { [weak self] in
            // ContinuousClock keeps counting while the Mac sleeps, so an overdue cue fires on wake.
            try? await Task.sleep(for: .seconds(max(next.timeIntervalSinceNow, 0) + 0.5))
            guard !Task.isCancelled else { return }
            self?.scheduleCues()
        }
    }

    /// T−10 peeks once with mint eyes; T−3 opens the card once without taking focus (§9.3, §36.2).
    /// shortcut: ignores screen sharing and full-screen apps (§8 asks to hold pop-outs); add with display contexts.
    private func evaluateCue() {
        let cue = app.agenda.cue(now: .now, tasks: app.dueTasks)
        if let until = model.sleepyUntil, Date.now >= until { model.sleepyUntil = nil }
        if !model.briefing {
            model.mood = cue != nil ? .headsUp
                : model.sleepyUntil != nil ? .sleepy
                : app.eveningDue ? .evening
                : .idle
        }
        // 21:30: one evening nudge per day (§9.4), only when nothing else is speaking.
        let day = HabitDay.key(app.habitToday)
        if !AppModel.isNotchEdition, cue == nil, app.eveningDue, eveningShown != day, model.level == .rest {
            eveningShown = day
            model.evening = true
            show(.peek, closingAfter: 10)
            AccessibilityNotification.Announcement("Plan tomorrow?").post()
        }
        if cue == nil, model.level == .rest { spendNudge(day: day); replyDigest() }
        guard let cue else {
            if autoOpened && model.level == .open { close() }
            return
        }
        let kind = switch cue {
        case .headsUp, .dueSoon: "headsUp"
        case .imminent: "imminent"
        case .due: "due"
        }
        guard spoken[cue.id, default: []].insert(kind).inserted else { return }
        // A meeting or reminder coming up: one chime, the first time it shows (Blink for Users).
        if AppModel.isNotchEdition { app.play(.ready, enabledBy: AppModel.notchSoundKey) }
        switch cue {
        case .headsUp, .dueSoon: if model.level == .rest { show(.peek, closingAfter: 8) }
        // P0: open without focus; closes 5 min later or on a click elsewhere.
        case .imminent, .due: if model.level != .open { show(.open, closingAfter: nil) }
        }
        // Only P0/P1 speak (§36.2); the notch itself is out of VoiceOver's reach.
        AccessibilityNotification.Announcement(app.agenda.statusLine(now: .now, tasks: app.dueTasks)).post()
    }

    /// First unlock of the day: Good morning eyes and today's brief (§9.2).
    /// Fires on screen unlock, and once when Blink starts (at login, if the owner turned that on).
    private func morningBriefIfFirstToday() {
        // While locked the brief waits for the next unlock instead of being used up unseen.
        guard app.calendarAccess == .granted, !app.locked else { return }
        let today = Calendar.current.startOfDay(for: .now)
        if let last = UserDefaults.standard.object(forKey: "lastBrief") as? Date, last >= today { return }
        UserDefaults.standard.set(Date.now, forKey: "lastBrief")
        Task {
            await app.reloadAgenda()
            model.sleepyUntil = nil
            model.briefing = true
            model.mood = .morning
            show(.open, closingAfter: 60)
            AccessibilityNotification.Announcement("Good morning. \(app.agenda.briefLine(now: .now, tasksDue: app.tasksDueToday))").post()
        }
    }

    /// The owner's shortcuts (Settings › Shortcuts), and fn twice for dictation when it's on.
    private func registerShortcuts() {
        hotkeys = [] // the old ones go first, so a shortcut moved from one action to another never fires both
        var taken: [String] = []
        hotkeys = BlinkShortcut.allCases.enumerated().compactMap { index, shortcut in
            guard shortcut.feature.map(app.has) ?? true else { return nil }
            return shortcut.combo.map {
                let hotkey = GlobalHotkey(id: UInt32(index + 1), combo: $0) { [weak self] in self?.run(shortcut) }
                if !hotkey.registered { taken.append(shortcut.rawValue) }
                return hotkey
            }
        }
        UserDefaults.standard.set(taken.joined(separator: ","), forKey: BlinkShortcut.takenKey)
        fnMonitor = nil
        guard UserDefaults.standard.bool(forKey: BlinkShortcut.fnTwiceKey) else { return }
        fnMonitor = FnMonitor(key: BlinkShortcut.twiceKey, tapped: { [weak self] tap in
            guard let app = self?.app else { return }
            // Two presses start; once listening, one press types it.
            if app.dictation.isListening || tap == .double { Task { await app.toggleDictation() } }
        }, escape: { [weak self] in
            guard let app = self?.app, app.dictation.isListening else { return }
            Task { await app.cancelDictation() }
        })
    }

    private func run(_ shortcut: BlinkShortcut) {
        switch shortcut {
        case .ask: toggleChat()
        case .clipboard: toggleClipboard()
        case .search: toggleSearch()
        case .notes: Task { await app.toggleNotes() }
        case .dictate: Task { await app.toggleDictation() }
        case .command: Task { await app.toggleCommand() }
        }
    }

    /// Opens a level by itself: never key, so typing stays in the user's app.
    // MARK: Drop into Pocket (notch edition)


    private func dropHover(_ inside: Bool) {
        if inside {
            model.peekNote = NotchModel.dropPrompt
            if model.level == .rest { set(.peek) }
        } else {
            // Not now: a drop reports "left" first, and shrinking the shape under it loses the drop.
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(0.3))
                guard let self, self.model.peekNote == NotchModel.dropPrompt else { return }
                self.model.peekNote = nil
                if self.model.level == .peek { self.set(.rest) }
            }
        }
    }

    private func dropped(_ providers: [NSItemProvider]) -> Bool {
        if app.needsAccount { app.askToSignIn(); return false }
        guard clipboard.keep(providers) else { return false }
        let text = "Kept in Pocket"
        model.mood = .done
        model.peekNote = text
        show(.peek, closingAfter: 2)
        AccessibilityNotification.Announcement(text).post()
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            if self?.model.peekNote == text { self?.model.peekNote = nil }
            self?.evaluateCue()
        }
        return true
    }

    private func show(_ level: NotchModel.Level, closingAfter seconds: Double?, tab: NotchTab = .today) {
        if level == .open && AppModel.isNotchEdition {
            if !model.meeting, !model.clipboarding, !model.searching { model.chatting = true; model.dayFirst = true }
            UserDefaults.standard.set(tab.rawValue, forKey: "notch.tab")
            panel?.allowsKey = true // takes the keyboard once clicked; doesn't steal it now
        }
        set(level)
        autoPeeking = level == .peek
        autoOpened = level == .open
        autoClose?.cancel()
        guard let seconds else { return }
        autoClose = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard let self, !Task.isCancelled, self.model.level == level,
                  !self.shapeRect().contains(NSEvent.mouseLocation) else { return }
            self.close()
        }
    }

    /// Puts the panel over the built-in display's notch, sized for the largest level. With no notch anywhere (an external
    /// display, or the lid closed), Blink draws its own small black notch at the top of the main screen's menu bar.
    /// shortcut: one screen at a time (the notched one, else the menu bar screen); follow the active screen when asked.
    private func place() {
        let notched = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 })
        guard let screen = notched ?? NSScreen.screens.first else {
            panel?.orderOut(nil)
            return
        }
        if notched != nil {
            let side = (screen.auxiliaryTopLeftArea?.width ?? 0) + (screen.auxiliaryTopRightArea?.width ?? 0)
            model.notchSize = CGSize(width: screen.frame.width - side, height: screen.safeAreaInsets.top)
        } else {
            let menuBar = max(screen.frame.maxY - screen.visibleFrame.maxY, 24)
            model.notchSize = CGSize(width: Self.drawnNotchWidth, height: menuBar)
        }
        let size = CGSize(width: max(model.size(for: .rest).width, NotchModel.chatWidth),
                          height: model.notchSize.height + 8 + NotchModel.maxGlanceHeight + 20
                              + NotchModel.inputGap + NotchModel.inputHeight + 12)
        let frame = NSRect(x: screen.frame.midX - size.width / 2, y: screen.frame.maxY - size.height,
                           width: size.width, height: size.height)

        let panel = self.panel ?? makePanel()
        self.panel = panel
        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()
    }

    /// The notch Blink draws on screens without one: about a MacBook notch's width, over the empty middle of the menu bar.
    private static let drawnNotchWidth: CGFloat = 185

    private func makePanel() -> NotchPanel {
        let panel = NotchPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .mainMenu + 3
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.isMovable = false
        panel.ignoresMouseEvents = true
        panel.acceptsMouseMovedEvents = true
        panel.sharingType = app.notchInRecordings ? .readOnly : .none // hidden from screen capture and sharing (§36.1) unless the owner allows it
        panel.appearance = NSAppearance(named: .darkAqua) // the notch is black hardware: dark even when the app is set to Light
        panel.contentView = NotchHostingView(rootView: NotchView(model: model, app: app, clipboard: clipboard,
                                                                      open: { [weak self] in self?.openChat() },
                                                                      plan: { [weak self] in self?.planTomorrow() },
                                                                      planDay: { [weak self] in self?.planToday() },
                                                                      close: { [weak self] in self?.close() },
                                                                      dropHover: { [weak self] in self?.dropHover($0) },
                                                                      dropped: { [weak self] in self?.dropped($0) ?? false }))
        return panel
    }

    /// The shape's current rectangle in screen coordinates.
    private func shapeRect() -> NSRect {
        guard let frame = panel?.frame else { return .zero }
        let size = model.size(for: model.level)
        var rect = NSRect(x: frame.midX - size.width / 2, y: frame.maxY - size.height, width: size.width, height: size.height)
        if model.inputOut {
            rect = rect.union(NSRect(x: rect.minX, y: rect.minY - NotchModel.inputGap - NotchModel.inputHeight,
                                     width: rect.width, height: NotchModel.inputGap + NotchModel.inputHeight))
        }
        return rect
    }

    /// Clicks pass through everywhere except the shape; hover peeks after 150 ms and closes 350 ms after leaving (§36.2).
    /// shortcut: fast pointer passes aren't filtered (only the 150 ms delay) and this has no test; add both if peeks fire by accident.
    private func pointerMoved() {
        // With a hidden rest style there is nothing to hover at rest.
        let restVisible = model.level != .rest || RestStyle.current == .ears || model.notesShown
        let inside = restVisible && shapeRect().contains(NSEvent.mouseLocation)
        panel?.ignoresMouseEvents = !inside
        if model.hovering != inside { model.hovering = inside }
        if inside {
            leaveTask?.cancel()
            leaveTask = nil
            guard model.level == .rest, hoverTask == nil else { return }
            hoverTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(Tokens.Motion.hoverIntentIn))
                guard let self, !Task.isCancelled, self.model.level == .rest else { return }
                self.set(.peek)
            }
        } else {
            hoverTask?.cancel()
            hoverTask = nil
            guard model.level == .peek, !autoPeeking, leaveTask == nil else { return }
            leaveTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(Tokens.Motion.hoverGraceOut))
                guard let self, !Task.isCancelled else { return }
                self.leaveTask = nil
                if self.model.level == .peek { self.set(.rest) }
            }
        }
    }

    /// ⌃⌥Space or "Ask Blink…": opens the chat with the keyboard in it; again closes it.
    /// ⌃⌥V or "Clipboard…": the history with the keyboard in its search field; again closes it.
    func toggleClipboard() {
        guard !showLockInstead() else { return }
        if AppModel.isNotchEdition { return toggleTab(.pocket) }
        if model.level == .open && model.clipboarding { close(); return }
        model.chatting = false
        model.searching = false
        model.meeting = false
        model.clipboarding = true
        if model.level == .open, let panel {
            panel.allowsKey = true
            panel.makeKey()
        } else {
            open()
        }
    }

    /// ⌃⌥K or "Search…": search with the keyboard in it; again closes it.
    func toggleSearch() {
        guard !showLockInstead() else { return }
        if AppModel.isNotchEdition { return toggleTab(.notes) }
        if model.level == .open && model.searching { close(); return }
        model.chatting = false
        model.clipboarding = false
        model.meeting = false
        model.searching = true
        if model.level == .open, let panel {
            panel.allowsKey = true
            panel.makeKey()
        } else {
            open()
        }
    }

    /// Notch edition: a shortcut opens its tab, with the bar; pressed again while there, it closes.
    private func toggleTab(_ tab: NotchTab) {
        let here = UserDefaults.standard.string(forKey: "notch.tab") == tab.rawValue
        if model.level == .open && here && model.chatting && model.dayFirst { close(); return }
        UserDefaults.standard.set(tab.rawValue, forKey: "notch.tab")
        model.clipboarding = false
        model.searching = false
        model.meeting = false
        model.chatting = true
        model.dayFirst = true
        if model.level == .open, let panel {
            panel.allowsKey = true
            panel.makeKey()
        } else {
            open()
        }
    }

    func toggleChat() {
        guard !showLockInstead() else { return }
        if model.level == .open && model.chatting && !model.dayFirst { close(); return }
        model.clipboarding = false
        model.searching = false
        model.meeting = false
        model.chatting = true
        model.dayFirst = false
        if model.level == .open, let panel {
            panel.allowsKey = true
            panel.makeKey()
        } else {
            open()
        }
    }

    /// A click on the notch: the day, with the keyboard in the ask box below it; an earlier chat comes back once
    /// something is asked (or with ⌃⌥Space). Cards like the Meet invite or the clipboard stay as they are.
    func openChat() {
        guard !showLockInstead(), !model.meeting, !model.clipboarding, !model.searching else { return }
        if model.level == .open && model.chatting { return }
        if app.meetDraft != nil && !AppModel.isNotchEdition {
            model.meeting = true // a half-written invite comes back where it was left
        } else if AppModel.isNotchEdition || !(model.evening || app.eveningDue || app.timer != nil || app.finishedTimer != nil) {
            // Notch edition: the tabs hold the timer and the invite, so a click always brings the day and the bar.
            // The evening card and a running timer keep their own controls; otherwise the click opens the day and chat.
            model.chatting = true
            model.dayFirst = true
        }
        if model.level == .open, let panel {
            panel.allowsKey = true
            panel.makeKey()
        } else {
            open()
        }
    }

    func open() {
        guard !showLockInstead(), model.level != .open, let panel else { return }
        previousApp = NSWorkspace.shared.frontmostApplication
        if AppModel.isNotchEdition { app.play(.open, enabledBy: AppModel.notchSoundKey) }
        set(.open)
        Task { await app.loadActions() }
        panel.allowsKey = true
        panel.makeKey() // for Esc; the panel never activates Blink
    }

    /// Morning brief's "Plan my day": the chat, asked to fit today's open tasks around the calendar (proposals only).
    func planToday() {
        model.briefing = false
        model.dayFirst = false // the plan shows when it arrives
        if !(model.level == .open && model.chatting) { toggleChat() }
        Task { await app.ask("Plan the rest of my day around my calendar and open tasks, with realistic times, and propose them.") }
    }

    /// Evening card's "Plan with Blink": switch the open notch to the chat and ask Claude for tomorrow's plan.
    func planTomorrow() {
        model.evening = false
        model.dayFirst = false
        if !(model.level == .open && model.chatting) { toggleChat() }
        Task { await app.planTomorrow() }
    }

    /// While Blink is locked the notch stays shut; the window comes forward with its unlock prompt instead.
    private func showLockInstead() -> Bool {
        if app.needsAccount { app.askToSignIn(); return true }
        guard app.locked else { return false }
        app.showWindow()
        return true
    }

    /// Finished jobs not yet shown (they arrived while the notch was open, or during another notice's peek).
    private var notices: [AppModel.Notice] = []
    private var showingNotices = false

    /// Peeks each waiting notice in turn; stops while the owner has the notch open (close() picks up the rest).
    private func showNotices() {
        guard !showingNotices else { return }
        showingNotices = true
        Task { [weak self] in
            // While locked they wait (unlocking shows them), so nothing is read aloud past the lock.
            while let self, self.model.level != .open, !self.app.locked, !self.notices.isEmpty {
                await self.announce(self.notices.removeFirst())
            }
            self?.showingNotices = false
        }
    }

    /// Peeks with a finished job ("💡 6 post ideas ready"), Done eyes (or Concerned when it failed), for 6 seconds.
    private func announce(_ notice: AppModel.Notice) async {
        model.mood = notice.failed ? .concerned : .done
        model.peekNote = notice.text
        show(.peek, closingAfter: 6)
        app.play(notice.failed ? .failed : .ready, enabledBy: AppModel.notchSoundKey)
        AccessibilityNotification.Announcement(notice.text).post()
        try? await Task.sleep(for: .seconds(6))
        if model.peekNote == notice.text { model.peekNote = nil }
        evaluateCue()
    }

    func close() {
        guard let panel else { return }
        autoClose?.cancel()
        if AppModel.isNotchEdition, model.level == .open { app.play(.close, enabledBy: AppModel.notchSoundKey) }
        set(.rest)
        // Finished while the notch was open: say it now, once it has closed.
        if !notices.isEmpty {
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(400))
                self?.showNotices()
            }
        }
        model.chatting = false
        model.clipboarding = false
        model.searching = false
        model.meeting = false // the draft stays: clicking away to copy an address mustn't lose the invite
        model.evening = false
        panel.allowsKey = false
        // Hand the keyboard back to the app that had it (§36.2).
        if let previousApp, previousApp != NSRunningApplication.current { previousApp.activate() }
        previousApp = nil
        pointerMoved()
    }

    private func set(_ level: NotchModel.Level) {
        // The app lock covers the notch too: cues and the morning brief can't open it over the lock (§36.5).
        // Peeks too: they show meeting titles, mail senders and spending.
        if level != .rest && (app.locked || app.needsAccount) { return }
        let m = Tokens.Motion.self
        let spring = switch level {
        case .rest: m.close
        case .peek: m.peek
        case .open: m.open
        }
        // Reduce Motion: the shape snaps and only the content fades (tokens: spring rm).
        withAnimation(reduceMotion ? nil : spring.animation) {
            model.level = level
        }
        if level != .peek { autoPeeking = false }
        if level != .open { autoOpened = false }
        // The shape changed under a still pointer: no glow on a notch the pointer has left.
        if model.hovering && !shapeRect().contains(NSEvent.mouseLocation) { model.hovering = false }
        if level == .rest && model.briefing {
            model.briefing = false // brief seen: Morning → Idle (§7)
            evaluateCue()
        }
    }
}

struct NotchView: View {
    let model: NotchModel
    let app: AppModel
    let clipboard: ClipboardStore
    let open: () -> Void
    let plan: () -> Void
    let planDay: () -> Void
    let close: () -> Void
    let dropHover: (Bool) -> Void
    let dropped: ([NSItemProvider]) -> Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(RestStyle.key) private var restStyle = RestStyle.ears

    var body: some View {
        // Once a minute, never per frame: keeps the countdown current at ~0 CPU.
        TimelineView(.everyMinute) { context in
            let statusLine = app.agenda.statusLine(now: context.date, tasks: app.dueTasks)
            shape(statusLine: statusLine, now: context.date)
                // A hidden copy keeps the glance's real height current, so the shape opens straight to the right size.
                .background(alignment: .top) {
                    glance(statusLine: statusLine, now: context.date)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(width: model.size(for: .open).width)
                        .hidden()
                        .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { height in
                            // Open: the shape follows its content on the morph spring (a tab switch, a new row).
                            if model.level == .open && !reduceMotion {
                                withAnimation(Tokens.Motion.morph.animation) { model.glanceHeight = height }
                            } else {
                                model.glanceHeight = height
                            }
                        }
                }
        }
    }

    /// The notch edition opens on its tabs (with the typing bar below) unless something else asked for the space:
    /// the clipboard or search shortcut, a Meet booking, or a chat that's under way.
    private var showsTabs: Bool {
        guard !model.clipboarding, !model.searching else { return false }
        return !model.chatting || ((app.chat.isEmpty || model.dayFirst) && model.input.isEmpty && !app.thinking)
    }

    @ViewBuilder
    private func glance(statusLine: String, now: Date) -> some View {
        if model.meeting, let draft = app.meetDraft {
            MeetPanel(app: app, done: close, shown: draft)
        } else if AppModel.isNotchEdition && showsTabs {
            NotchTabsView(app: app, clipboard: clipboard, done: close, openInvite: { [model] in model.chatting = false; model.meeting = true })
        } else if model.showsCard(app) {
            GlanceView(app: app, statusLine: statusLine, agenda: app.agenda, tasks: app.dueTasks, access: app.calendarAccess, now: now,
                       briefing: model.briefing, done: close,
                       card: app.pending.first.map { CardView(action: $0, count: app.pending.count, problem: app.actionProblem, app: app) },
                       planDay: planDay)
        } else if model.chatting {
            ChatPanel(app: app, input: model.input, pick: { [model] in model.input = $0 }, today: { [model] in model.dayFirst = true })
        } else if model.clipboarding {
            ClipboardPanel(store: clipboard, done: close)
        } else if model.searching {
            SearchPanel(app: app, done: close)
        } else if app.timer != nil || app.finishedTimer != nil {
            TimerCard(app: app)
        } else if model.evening || app.eveningDue {
            EveningView(app: app, plan: plan)
        } else { // /meet before its draft arrives
            GlanceView(app: app, statusLine: statusLine, agenda: app.agenda, tasks: app.dueTasks, access: app.calendarAccess, now: now,
                       briefing: model.briefing, done: close,
                       card: app.pending.first.map { CardView(action: $0, count: app.pending.count, problem: app.actionProblem, app: app) },
                       planDay: planDay)
        }
    }

    private func shape(statusLine: String, now: Date) -> some View {
        let size = model.size(for: model.level)
        let radius = model.level == .rest ? Tokens.Radius.notchRest : Tokens.Radius.notchOpen
        return VStack(spacing: 8) {
            let timerEars = app.timer != nil && model.level != .open && model.mood.letsTimerShow
            // Notes below the camera (rest or a plain peek): the eyes step aside, the strip says what's happening.
            let notesStrip = model.notesShown && model.level != .open && model.peekNote == nil
            ZStack {
                // A running timer takes both ears: the eyes close to a line and fade, then the ring and clock come in.
                BlinkEyes(mood: model.mood, notchGap: model.notchSize.width)
                    .scaleEffect(y: (timerEars || notesStrip) && !reduceMotion ? 0.08 : 1)
                    .opacity(timerEars || notesStrip ? 0 : 1)
                    .animation(reduceMotion ? .easeInOut(duration: Tokens.Motion.eyeShapeReduceMotion.dur)
                                            : Tokens.Motion.eyeShape.animation, value: timerEars || notesStrip)
                if timerEars, let timer = app.timer {
                    TimerEars(timer: timer, gap: model.notchSize.width)
                        .transition(contentTransition)
                }
            }
                .frame(width: model.size(for: .rest).width, height: model.notchSize.height)
                .overlay(alignment: .bottomLeading) {
                    // Taking notes while the notch shows something else: a small red dot in the left ear.
                    if (app.noteTaker.isRunning || app.dictation.isListening) && !notesStrip {
                        Circle().fill(app.noteTaker.isRunning ? .red : .blue).frame(width: 5, height: 5).padding(.leading, 4).padding(.bottom, 5)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    // Waiting for you: a small dot in the right ear (§4).
                    if !app.pending.isEmpty {
                        Circle().fill(.orange).frame(width: 5, height: 5).padding(.trailing, 4).padding(.bottom, 5)
                    }
                }
                .accessibilityHidden(true)
            switch model.level {
            case .rest, .peek where notesStrip:
                if notesStrip {
                    NotesStrip(app: app).transition(contentTransition)
                }
            case .peek:
                HStack(spacing: 8) {
                    // Working on something: the pixel light says so before any words.
                    if app.thinking { PixelLoader(tint: .blue, size: 14) }
                    Text(model.peekNote ?? (app.thinking ? "Thinking" : model.evening ? "Plan tomorrow?" : statusLine))
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.white)
                        .lineLimit(3)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .transition(contentTransition)
            case .open:
                // Taller than the notch can open (a busy day): it scrolls instead of cutting off the last rows.
                Group {
                    if model.glanceHeight > NotchModel.maxGlanceHeight {
                        ScrollView { glance(statusLine: statusLine, now: now) }
                            .scrollIndicators(.automatic)
                            .frame(height: NotchModel.maxGlanceHeight)
                    } else {
                        glance(statusLine: statusLine, now: now)
                    }
                }
                .transition(contentTransition)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .background {
            // notch.hardware: always pure black. The hover glow sits under the content, so text keeps its contrast.
            ZStack {
                Color.black
                HoverGlow(active: model.hovering && !app.thinking)
            }
        }
        .overlay {
            // Inside the notch only (tokens: glow.rule).
            ThinkingGlow(active: app.thinking && model.level == .open)
        }
        .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius, style: .continuous))
        .contentShape(UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius, style: .continuous))
        // Open, the click belongs to what's inside (fields, buttons): a tap on the whole shape would swallow it.
        .gesture(TapGesture().onEnded(open), including: model.level == .open ? .subviews : .all)
        // Images, files and text dragged onto the notch land in Pocket. No types (nothing taken) outside the notch edition.
        .onDrop(of: AppModel.isNotchEdition ? [.fileURL, .image, .plainText] : [],
                isTargeted: Binding(get: { model.peekNote == NotchModel.dropPrompt }, set: dropHover),
                perform: dropped)
        .contextMenu {
            if app.noteTaker.isRunning {
                Button(app.noteTaker.isPaused ? "Resume Notes" : "Pause Notes") { app.noteTaker.setPaused(!app.noteTaker.isPaused) }
                Button("Stop and Save Notes") { Task { await app.stopNotes() } }
            } else if app.has(.meetingRecording) {
                Button("Take Meeting Notes") { Task { _ = await app.startNotes() } }
            }
            Button("Start Focus (25 min)") { app.startFocus() }
            Menu("Timer") {
                ForEach([5, 10, 15, 30, 60], id: \.self) { m in Button("\(m) min") { app.startTimer(minutes: Double(m)) } }
            }
            if app.timer != nil { Button("Stop Timer") { app.stopTimer() } }
            Divider()
            if !AppModel.isNotchEdition { // the notch edition has no main window
                Button("Open Blink") { app.showWindow() }
            }
            Button("Settings…") { app.openSettings() }
            Button("Quit Blink") { NSApp.terminate(nil) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Blink")
        .accessibilityValue([
            app.timer.map { "\($0.label) \($0.isPaused ? "paused, " : "")\(FocusTimer.clock($0.remaining(now: now))) left" },
            statusLine,
            app.pending.isEmpty ? nil : "\(app.pending.count) waiting for you",
            app.noteTaker.isRunning ? (app.noteTaker.isPaused ? "Notes paused" : "Taking notes") : nil,
        ].compactMap(\.self).joined(separator: ". "))
        .accessibilityAction(named: "Open", open)
        .accessibilityActions {
            if app.noteTaker.isRunning {
                Button(app.noteTaker.isPaused ? "Resume Notes" : "Pause Notes") { app.noteTaker.setPaused(!app.noteTaker.isPaused) }
            }
        }
        .opacity(model.level == .rest && restStyle != .ears && !model.notesShown ? 0 : 1)
        // Behind the notch, so the droplet's hidden sliver never covers what the notch shows.
        .background(alignment: .top) {
            SplitInput(app: app, notch: model, progress: model.inputOut ? 1 : 0, notchBottom: size.height,
                       notchWidth: size.width, width: model.size(for: .open).width - 24)
                // Opening: the shape first, then the bubble pulls free with a little wobble. Closing: it tucks back in first.
                .animation(reduceMotion ? nil : (model.inputOut
                    ? .spring(response: 0.62, dampingFraction: 0.62).delay(Tokens.Motion.contentDelay)
                    : .spring(response: 0.34, dampingFraction: 0.92)), value: model.inputOut)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// Content follows the shape: in after a short delay, out quickly before the shape closes (tokens: choreography).
    private var contentTransition: AnyTransition {
        let m = Tokens.Motion.self
        let move: AnyTransition = reduceMotion ? .opacity : .opacity.combined(with: .offset(y: -6))
        return .asymmetric(
            insertion: move.animation(m.content.animation.delay(m.contentDelay)),
            removal: .opacity.animation(.easeIn(duration: m.contentOut.dur))
        )
    }
}

/// Level 2: the brief or today's remaining events and reminders, with Join for an imminent meeting.
/// Not gated by the app lock yet; gate it when the Mac lock policy for the notch is decided (§36.5).
struct GlanceView: View {
    var app: AppModel?
    let statusLine: String
    let agenda: Agenda
    let tasks: [DueItem]
    let access: CalendarReader.Access
    let now: Date
    let briefing: Bool
    let done: () -> Void
    /// The first Ask-First card, shown above the agenda.
    let card: CardView?
    /// "Plan my day" on the morning brief.
    var planDay: (() -> Void)?

    var body: some View {
        let allEvents = agenda.today(now: now)
        let events = Array(allEvents.prefix(3))
        // Reminders and tasks due today, after the meetings; four lines at most, then "N more today".
        let endOfToday = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now)) ?? now
        let allDue = agenda.dueItems(adding: tasks).filter { $0.due < endOfToday }
        let due = Array(allDue.prefix(max(0, 4 - events.count)))
        let hidden = allEvents.count + allDue.count - events.count - due.count
        VStack(alignment: .leading, spacing: 6) {
            if let card {
                card
                Divider().overlay(.white.opacity(0.2))
            }
            Text(briefing ? "Good morning" : statusLine)
                .font(.title3.weight(.semibold))
            if briefing {
                let dueToday = tasks.filter { $0.due < endOfToday }.count
                Text(agenda.briefLine(now: now, tasksDue: dueToday)).foregroundStyle(.white.opacity(0.7))
                if let planDay {
                    Button(action: planDay) { Label("Plan my day", systemImage: "sun.max") }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .padding(.top, 2)
                }
            }
            if let app {
                ForEach(app.importantMail.filter { $0.status != .drafted }.prefix(2)) { message in
                    HStack(spacing: 8) {
                        Image(systemName: "envelope.badge").foregroundStyle(.red)
                        Text("\(message.sender): \(message.reason.isEmpty ? message.subject : message.reason)").lineLimit(1)
                            .onTapGesture { if let url = message.mailURL { NSWorkspace.shared.open(url); done() } }
                            .accessibilityAddTraits(.isButton)
                            .accessibilityAction(named: "Open in Apple Mail") { if let url = message.mailURL { NSWorkspace.shared.open(url); done() } }
                            .help("Open in Apple Mail")
                        Spacer(minLength: 8)
                        // The mail's first next step ("Add to Calendar"), else Draft when someone waits for an answer.
                        if let step = message.nextSteps.first {
                            let saved = app.savedSteps.contains("\(message.id)#0")
                            Button(saved ? "Added" : NextStepChips.verb(step.kind)) { Task { await app.save(step, from: message, index: 0) } }
                                .buttonStyle(.plain).foregroundStyle(saved ? .green : .mint)
                                .disabled(saved)
                                .help(NextStepChips.text(step))
                                .accessibilityLabel(saved ? "Added: \(step.title)" : "\(NextStepChips.verb(step.kind)): \(NextStepChips.text(step))")
                        } else if message.needsReply {
                            Button("Draft") { Task { await app.reviewReply(to: message, reuse: false) } }
                                .buttonStyle(.plain).foregroundStyle(.mint)
                                .disabled(app.draftingMail.contains(message.id))
                        }
                        Button("Clear") { Task { await app.finish([message]) } }
                            .help("Clear this mail from Blink. Anything you added from it stays.")
                            .buttonStyle(.plain).foregroundStyle(.mint)
                    }
                }
            }
            if let app {
                // Waiting for a reply, beyond the important ones shown above: one line, Review opens the Inbox.
                let shownImportant = Set(app.importantMail.filter { $0.status != .drafted }.prefix(2).map(\.id))
                let waiting = app.awaitingReply.filter { !shownImportant.contains($0.id) }
                if !waiting.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "arrowshape.turn.up.left").foregroundStyle(.mint)
                        Text(waiting.count == 1 ? "\(waiting[0].sender) is waiting for your reply" : "\(waiting.count) emails are waiting for your reply").lineLimit(1)
                        Spacer(minLength: 8)
                        Button("Review") {
                            app.openPage = "inbox"
                            app.showWindow()
                            done()
                        }
                        .buttonStyle(.plain).foregroundStyle(.mint)
                        Button("Clear") { Task { await app.finish(waiting) } }
                            .help("Clear these emails from Blink. You can undo this.")
                            .buttonStyle(.plain).foregroundStyle(.mint)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            if access != .granted {
                Text("Your next meeting and today's reminders show here once Calendar is connected.")
                    .foregroundStyle(.white.opacity(0.7))
            } else if events.isEmpty && due.isEmpty && !briefing {
                Text("Nothing else on your calendar today.")
                    .foregroundStyle(.white.opacity(0.7))
            }
            ForEach(events) { event in
                HStack(spacing: 8) {
                    Text(event.start, format: .dateTime.hour().minute())
                        .monospacedDigit()
                        .foregroundStyle(.mint) // mood.headsUp: time
                    Text(event.title).lineLimit(1)
                    if event.joinable(at: now) || event.start <= now { Spacer(minLength: 8) }
                    if event.joinable(at: now), let url = event.joinURL {
                        Button("Join") {
                            NSWorkspace.shared.open(url)
                            done()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    // Only for meetings (a call link or other people): gym or a class alone gets no Take Notes.
                    if event.joinable(at: now) || event.start <= now, event.joinURL != nil || !event.attendees.isEmpty,
                       let app, app.has(.meetingRecording), !app.noteTaker.isRunning {
                        Button("Take Notes") { Task { _ = await app.startNotes(for: event) } }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .help("Turn what's said into notes on this Mac. Tell everyone first.")
                    }
                    // Once it has started: the owner can say it's over, so the notch stops counting "started 16 min ago".
                    if event.start <= now, let app {
                        Button("Done") { app.finishMeeting(event) }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .accessibilityLabel("Mark \(event.title) as done")
                            .accessibilityInputLabels(["Done", "Mark \(event.title) as done"])
                    }
                }
            }
            ForEach(due) { item in
                HStack(spacing: 8) {
                    Text(item.due, format: .dateTime.hour().minute())
                        .monospacedDigit()
                        .foregroundStyle(item.due < now ? .orange : .mint)
                    if let app {
                        Button { Task { await app.complete(id: item.id) } } label: { Image(systemName: "circle") }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Mark \(item.title) as done")
                    }
                    Text(item.title).lineLimit(1)
                    if let app {
                        Spacer(minLength: 6)
                        Menu {
                            ForEach(Later.choices(now: now), id: \.title) { choice in
                                Button(choice.title) { Task { await app.moveLater(id: item.id, to: choice.date) } }
                            }
                        } label: { Image(systemName: "clock.arrow.circlepath") }
                            .menuStyle(.borderlessButton)
                            .menuIndicator(.hidden)
                            .fixedSize()
                            .help("Later")
                            .accessibilityLabel("Later: \(item.title)")
                    }
                }
            }
            if hidden > 0, let app {
                Button("\(hidden) more today") {
                    app.openPage = "calendar"
                    app.showWindow()
                    done()
                }
                .buttonStyle(.plain).foregroundStyle(.mint)
            }
            if let app { UndoChipRow(app: app) }
            if let app { TimerQuickStarts(app: app).padding(.top, 2) }
        }
        .font(.callout)
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
    }
}
/// The conversation inside the notch: your question as a quiet line, Blink's answer as clear text, any card it
/// proposed. Typing happens in the bubble below (SplitInput).
struct ChatPanel: View {
    let app: AppModel
    /// What's being typed below; a "/" command (or plain words like "remind me to…") shows its preview here.
    var input = ""
    /// Fills the box (a tapped "/" suggestion).
    var pick: (String) -> Void = { _ in }
    /// Back to the day view.
    var today: () -> Void = {}

    private var commandShown: Bool {
        input.trimmingCharacters(in: .whitespaces).hasPrefix("/") || QuickCommand.parse(input, has: app.has) != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            UndoChipRow(app: app)
            // Chat needs a working AI key; say so here, where it's tried, with the way to fix it. "/" commands still work.
            if app.aiKeyMissing, !commandShown, let step = app.setupSteps.first(where: { $0.id == .aiKey }) {
                NeedsSetup(step: step, model: app)
            }
            if commandShown {
                CommandHint(input: input, has: app.has, pick: pick)
            } else if app.chat.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Ask \(AssistantName.current)").font(.title3.weight(.semibold))
                    Text("“What's left today?” · “Plan my afternoon”")
                        .font(.callout).foregroundStyle(.white.opacity(0.55))
                    Text("Or just say it: “remind me to call Sam at 4pm” · “task send invoice friday” · “timer 10 min”")
                        .font(.callout).foregroundStyle(.white.opacity(0.55))
                }
            } else {
                if !app.thinking {
                    HStack {
                        Button("Today", systemImage: "chevron.left", action: today)
                            .buttonStyle(.plain).font(.caption).foregroundStyle(.white.opacity(0.55))
                            .help("Back to your day")
                        Spacer()
                        Button("New Chat") { app.clearChat() }
                            .buttonStyle(.plain).font(.caption).foregroundStyle(.white.opacity(0.55))
                            .help("Start a new chat (/clear)")
                            .accessibilityLabel("New chat")
                    }
                }
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(app.chat.suffix(6)) { turn in line(turn).id(turn.id) }
                            if app.thinking {
                                if let words = app.streaming, !words.isEmpty {
                                    line(.init(role: .assistant, text: words)).id("thinking")
                                } else {
                                    HStack(spacing: 8) {
                                        PixelLoader(tint: .blue)
                                        Text("Thinking").font(.callout.weight(.medium)).foregroundStyle(.white.opacity(0.8))
                                        if AppModel.isNotchEdition {
                                            Spacer()
                                            Button("Stop") { app.stopAsk() }.buttonStyle(PressStyle())
                                                .font(.callout.weight(.medium))
                                                .padding(.horizontal, 10).padding(.vertical, 3)
                                                .background(.white.opacity(0.12), in: .capsule)
                                        }
                                    }
                                    .id("thinking")
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 160)
                    .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.1)],
                                         startPoint: .top, endPoint: .bottom))
                    .onChange(of: app.chat.count) {
                        withAnimation { proxy.scrollTo(app.chat.last?.id, anchor: .bottom) }
                    }
                    .onChange(of: app.streaming) { proxy.scrollTo("thinking", anchor: .bottom) }
                }
            }
            if !app.quickReplies.isEmpty && !app.thinking {
                HStack(spacing: 6) {
                    ForEach(app.quickReplies, id: \.self) { reply in
                        Button(reply) { Task { await app.quickReply(reply) } }
                            .buttonStyle(.plain)
                            .font(.callout)
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(.white.opacity(0.12), in: .capsule)
                    }
                }
            }
            if let card = app.pending.first {
                CardView(action: card, count: app.pending.count, problem: app.actionProblem, app: app)
                    .padding(12)
                    .background(.white.opacity(0.06), in: .rect(cornerRadius: 14, style: .continuous))
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 22)
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private func line(_ turn: BlinkServer.ChatTurn) -> some View {
        if turn.role == .user {
            Label(turn.text, systemImage: "arrow.turn.down.right")
                .font(.callout)
                .foregroundStyle(.white.opacity(0.5))
                .lineLimit(2)
        } else {
            Text(Self.markdown(turn.text))
                .font(.body)
                .lineSpacing(2)
                .textSelection(.enabled)
        }
    }

    /// Claude writes light Markdown (bold, italics, links); show it formatted rather than as ** marks.
    static func markdown(_ text: String) -> AttributedString { ChatText.markdown(text) }
}

/// "✓ Task added: Pay rent · Undo" for a few seconds after something is added or ticked off (tokens: hold.undoChip).
struct UndoChipRow: View {
    let app: AppModel

    var body: some View {
        if let chip = app.undoChip {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                Text(chip.text).lineLimit(1)
                Spacer(minLength: 8)
                Button("Undo") { Task { await app.undo() } }.buttonStyle(.plain).foregroundStyle(.mint)
            }
            .font(.callout)
            .foregroundStyle(.white)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(.white.opacity(0.08), in: .capsule)
        }
    }
}

/// What a "/" command will do before Return: the parsed title and date, or the commands that match and an example.
struct CommandHint: View {
    let input: String
    /// Which parts of Blink this person has, so commands of switched-off parts don't show.
    var has: (Feature) -> Bool = { _ in true }
    /// Puts a command in the box when its row is clicked.
    var pick: (String) -> Void = { _ in }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let command = QuickCommand.parse(input, has: has) {
                Label(title(command), systemImage: symbol(command))
                    .font(.title3.weight(.semibold))
                    .lineLimit(2)
                Text(detail(command)).font(.callout).foregroundStyle(.white.opacity(0.7))
                Text("Press Return to add it").font(.caption).foregroundStyle(.white.opacity(0.45))
            } else {
                let name = input.trimmingCharacters(in: .whitespaces).prefix { !$0.isWhitespace }.lowercased()
                let matches = QuickCommand.suggestions(for: input, has: has)
                let rows = matches.isEmpty ? QuickCommand.available(has).filter { $0.name == name } : matches
                if rows.isEmpty {
                    Text("No command “\(name)”. Try /task, /remind, /note, /timer or /focus.")
                        .font(.callout).foregroundStyle(.orange)
                }
                ForEach(rows, id: \.name) { row in
                    Button { pick(row.name + " ") } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(row.name).font(.callout.monospaced().weight(.semibold)).foregroundStyle(.mint)
                            Text("\(row.about), e.g. \(row.example)").font(.callout).foregroundStyle(.white.opacity(0.6))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(row.name): \(row.about)")
                }
                if !matches.isEmpty { Text("Click one, or Tab to complete").font(.caption).foregroundStyle(.white.opacity(0.45)) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain) // the rows are buttons
    }

    private func title(_ command: QuickCommand) -> String {
        switch command {
        case .task(let title, _): "Task: \(title)"
        case .remind(let title, _): "Reminder: \(title)"
        case .note(let title): "Note: \(title)"
        case .timer(let minutes): "Timer: \(minutes.formatted()) min"
        case .focus: "Focus: 25 min"
        case .spent(let text): "Spent: \(text)"
        case .clear: "Clear this chat"
        case .meet(let title, _, _): title.isEmpty ? "New Google Meet" : "Meet: \(title)"
        case .notes(let stop): stop ? "Stop and save meeting notes" : "Take meeting notes"
        case .card(let table, let title, _, _): table.map { "Card in \($0): \(title)" } ?? "Card: \(title)"
        }
    }

    private func symbol(_ command: QuickCommand) -> String {
        switch command {
        case .task: "checkmark.circle"
        case .remind: "bell"
        case .note: "note.text"
        case .timer: "timer"
        case .focus: "brain.head.profile"
        case .spent: "eurosign.circle"
        case .clear: "trash"
        case .meet: "video"
        case .notes(let stop): stop ? "stop.circle" : "waveform"
        case .card: "rectangle.stack"
        }
    }

    private func detail(_ command: QuickCommand) -> String {
        switch command {
        case .task(_, let due), .remind(_, let due):
            guard let due else { return "No date. Add one at the end, like “tomorrow 9am” or “fri 4pm”." }
            return "Due \(due.formatted(.dateTime.weekday(.wide).day().month().hour().minute()))"
        case .note: return "Starts a note you can finish in Blink › Notes."
        case .timer: return "Counts down in the notch, with one chime at the end."
        case .focus: return "Then a 5-minute break; a long break after every fourth."
        case .spent: return "Blink sorts each amount into a category and saves it to Money, with Undo."
        case .clear: return "Removes this conversation from this Mac. Cards waiting for your OK stay."
        case .meet(_, let start, let guests):
            let when = start.map { $0.formatted(.dateTime.weekday(.wide).day().month().hour().minute()) } ?? "the next half hour"
            return "Opens the invite card: \(when)\(guests.isEmpty ? "" : ", with \(guests.formatted())"). You check it, then Touch ID."
        case .notes(let stop):
            return stop ? "Saves the summary and transcript to Notes." : "Turns what's said into text on this Mac; the sound is never kept. Tell everyone first."
        case .card(let table, _, let due, let timed):
            let when = due.map { "Due " + $0.formatted(timed ? .dateTime.weekday(.wide).day().month().hour().minute() : .dateTime.weekday(.wide).day().month()) }
                ?? "No date. Add one at the end, like “fri 3pm”."
            return table == nil ? "\(when). Start with the table's name and a colon, like “Leads: Call Ana”." : "\(when), with Undo."
        }
    }
}

/// The input that splits off the notch like a droplet. A sliver of the notch's bottom and the bubble are drawn
/// blurred and then cut at an alpha threshold (the "gooey" metaball technique), so while they are close a smooth
/// liquid neck joins them and it pinches off by itself as the bubble moves away. `progress` 0 = inside the notch,
/// 1 = its own bubble below.
struct SplitInput: View, Animatable {
    let app: AppModel
    let notch: NotchModel
    var progress: Double
    let notchBottom: CGFloat
    let notchWidth: CGFloat
    let width: CGFloat
    @FocusState private var focused: Bool
    /// The box was clicked (or a pill was): it takes the whole bar and the pills step aside until it's empty again.
    @State private var expanded = false
    @AppStorage("notch.tab") private var notchTab = NotchTab.today
    @AppStorage(NotchTabsShown.key) private var hiddenTabs = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Ready-made starts for the common actions; a click puts the words in the box, the rest is typed.
    private static let pills: [(title: String, symbol: String, start: String)] = [
        ("Task", "checklist", "task "), ("Remind", "bell", "remind me to "), ("Note", "note.text", "note: "),
        ("Timer", "timer", "timer "), ("Meet", "video", "meeting with "),
    ]

    /// Notch edition: the pills start the typed commands ("/remind "), whose hint shows an example.
    private static let slash = ["Task": "/task ", "Remind": "/remind ", "Note": "/note ", "Timer": "/timer ", "Meet": "/meet "]

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    private static let goo: CGFloat = 9 // blur radius: shapes closer than about this merge

    var body: some View {
        let p = max(progress, 0) // may overshoot past 1 on the spring: that's the wobble
        // First a small round drop pulls down from the middle of the notch and pinches off; then it stretches wide.
        let drop: CGFloat = 0.55
        let stretch = p < drop ? 0 : min((p - drop) / (1 - drop), 1)
        let eased = 1 - pow(1 - stretch, 3)
        let dropSize = 26 + 14 * min(p / drop, 1)
        let w = dropSize + (width - dropSize) * eased
        let h = dropSize + (NotchModel.inputHeight - dropSize) * eased
        let start = notchBottom - h - 2 // fully tucked inside the notch's bottom edge
        let top = start + (NotchModel.inputGap + h + 2) * min(p / drop, 1) + max(p - 1, 0) * 30
        let canvasHeight = notchBottom + NotchModel.inputGap + NotchModel.inputHeight + 24

        ZStack(alignment: .top) {
            Canvas { context, size in
                context.addFilter(.alphaThreshold(min: 0.5, color: .black))
                context.addFilter(.blur(radius: Self.goo))
                context.drawLayer { layer in
                    let cx = size.width / 2
                    // Kept clear of the notch's rounded corners so nothing shows outside them.
                    let sliver = min(max(notchWidth - 2 * Tokens.Radius.notchOpen - 24, 60), 150) // pull from the middle
                    layer.fill(Path(CGRect(x: cx - sliver / 2, y: notchBottom - 40, width: sliver, height: 40)),
                               with: .color(.black))
                    layer.fill(Path(roundedRect: CGRect(x: cx - w / 2, y: top, width: w, height: h), cornerRadius: h / 2),
                               with: .color(.black))
                }
            }
            .frame(height: canvasHeight)

            // The crisp parts sit on the goo once the bubble is out.
            RoundedRectangle(cornerRadius: h / 2, style: .continuous)
                .strokeBorder(.white.opacity(focused ? 0.2 : 0.1))
                .frame(width: w, height: h)
                .offset(y: top)
                .opacity(p > 0.9 ? 1 : 0)
            field
                .frame(width: w, height: h)
                .offset(y: top)
                .opacity(p > 0.8 ? min((p - 0.8) * 5, 1) : 0)
        }
        .frame(maxWidth: .infinity)
        .opacity(p > 0.01 ? 1 : 0)
        .allowsHitTesting(p > 0.9)
        .onChange(of: p > 0.9) { _, out in if out { focused = true } }
    }

    private var field: some View {
        let open = expanded || !notch.input.isEmpty
        return HStack(spacing: 8) {
            if !open {
                HStack(spacing: 6) {
                    ForEach(Self.pills, id: \.title) { pill in
                        Button {
                            if AppModel.isNotchEdition && pill.title == "Timer" && !NotchTabsShown.hidden(hiddenTabs).contains(.timer) {
                                notchTab = .timer // the Timer tab has the buttons; nothing to type
                                notch.chatting = false
                                return
                            }
                            notch.input = AppModel.isNotchEdition ? Self.slash[pill.title] ?? pill.start : pill.start
                            expanded = true
                            focused = true
                        } label: {
                            Label(pill.title, systemImage: pill.symbol)
                                .font(.caption.weight(.medium))
                                .padding(.horizontal, 9).padding(.vertical, 5)
                                .background(.white.opacity(0.1), in: .capsule)
                                .foregroundStyle(.white.opacity(0.9))
                        }
                        .buttonStyle(.plain)
                        .help(AppModel.isNotchEdition && pill.title == "Timer" ? "Open the timer" : "Starts “\(pill.start.trimmingCharacters(in: .whitespaces))…”")
                    }
                }
                .fixedSize()
                .transition(.move(edge: .leading).combined(with: .opacity))
            }
            TextField(open ? "Ask \(AssistantName.current), or “remind me to…”" : "Ask \(AssistantName.current)…", text: Bindable(notch).input)
                .textFieldStyle(.plain)
                .font(.body)
                .foregroundStyle(.white)
                .focused($focused)
                .simultaneousGesture(TapGesture().onEnded { expanded = true })
                .onSubmit(send)
                // Tab finishes a command name: "/re" → "/remind ".
                .onKeyPress(.tab) {
                    guard let match = QuickCommand.suggestions(for: notch.input, has: app.has).first else { return .ignored }
                    notch.input = match.name + " "
                    return .handled
                }
            Button(action: send) {
                Image(systemName: "arrow.up.circle.fill").font(.title2)
                    .foregroundStyle(canSend ? Color.accentColor : .white.opacity(0.25))
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
            .accessibilityLabel("Send")
        }
        .padding(.leading, open ? 16 : 8)
        .padding(.trailing, 8)
        .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: open)
        // Empty and left: back to the pills.
        .onChange(of: focused) { _, now in if !now && notch.input.isEmpty { expanded = false } }
        .onChange(of: notch.input) { _, text in if text.isEmpty && !focused { expanded = false } }
    }

    private var canSend: Bool {
        let text = notch.input.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("/") { return QuickCommand.parse(text, has: app.has) != nil } // the panel says what's still missing
        return !app.thinking && !text.isEmpty
    }

    private func send() {
        guard canSend else { return }
        let message = notch.input
        notch.input = ""
        notch.dayFirst = false
        if let command = QuickCommand.parse(message, has: app.has) {
            if case .meet = command { notch.chatting = false; notch.meeting = true } // the invite card takes the notch
            Task { if let problem = await app.run(command) { app.announce(problem, failed: true) } }
        } else {
            Task { await app.ask(message) }
        }
    }
}

/// Hovered: a field of blue pixels rising from inside the bottom edge, brightest at its middle (the PixelLoader's look,
/// at the size of the notch). Each pixel twinkles slowly on its own beat; 15 fps, and only while hovered. Still under
/// Reduce Motion.
struct HoverGlow: View {
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Grid pitch and lit square, in points: big enough to read as pixels, not as a gradient.
    private static let pitch: CGFloat = 8, dot: CGFloat = 5

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 15, paused: !active || reduceMotion)) { context in
            let t = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
            Canvas { gc, size in
                let cols = Int(size.width / Self.pitch) + 1, rows = Int(size.height / Self.pitch) + 1
                let inset = (Self.pitch - Self.dot) / 2
                for row in 0..<rows {
                    for col in 0..<cols {
                        let x = CGFloat(col) * Self.pitch, y = CGFloat(row) * Self.pitch
                        // Distance from the bottom middle, across an ellipse as wide as the notch and 70% as tall.
                        let dx = (x - size.width / 2) / (size.width / 2), dy = (size.height - y) / (size.height * 0.7)
                        let falloff = max(0, 1 - (dx * dx + dy * dy).squareRoot())
                        guard falloff > 0 else { continue }
                        // Each pixel's own phase and speed, so they twinkle apart rather than pulse together.
                        let seed = Double((col &* 73 &+ row &* 151 &+ col &* row &* 17) % 101) / 100
                        let twinkle = 0.5 + 0.5 * sin(t * (0.8 + seed * 1.2) + seed * 2 * .pi)
                        let alpha = falloff * falloff * (0.25 + 0.75 * twinkle) * 0.38
                        let rect = CGRect(x: x + inset, y: y + inset, width: Self.dot, height: Self.dot)
                        gc.fill(Path(roundedRect: rect, cornerRadius: 1.2), with: .color(.blue.opacity(alpha)))
                    }
                }
            }
        }
        .opacity(active ? 1 : 0)
        .animation(.easeInOut(duration: Tokens.Motion.moodTint.dur), value: active)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// While Claude thinks: a soft blue and light-red glow inside the notch's bottom edge, drifting side to side.
/// 30 fps at most and fully paused otherwise (tokens: fps.ambient); still under Reduce Motion.
struct ThinkingGlow: View {
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / Tokens.Motion.ambientFPS, paused: !active || reduceMotion)) { context in
            let drift = reduceMotion ? 0 : sin(context.date.timeIntervalSinceReferenceDate * 2 * .pi / 4) * 0.3
            LinearGradient(colors: [.blue, .red.opacity(0.6), .blue],
                           startPoint: UnitPoint(x: -0.3 + drift, y: 0.5), endPoint: UnitPoint(x: 1.3 + drift, y: 0.5))
                .frame(height: 30)
                .blur(radius: 16)
                .opacity(0.8)
                .offset(y: 14) // half of it below the edge, so it reads as light along the bottom
                .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .opacity(active ? 1 : 0)
        .animation(.easeInOut(duration: 0.35), value: active)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The rest notch while a timer runs: the left ear drains a ring, the right ear rolls the clock.
/// Ticks once a second (digits roll, the ring steps), so nothing animates per frame between ticks.
struct TimerEars: View {
    let timer: FocusTimer
    let gap: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var wound = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = timer.remaining(now: context.date)
            let left = 1 - timer.progress(now: context.date)
            // Last minute of a running timer turns orange so the end never surprises you.
            let tint: Color = remaining <= 60 && !timer.isPaused ? .orange : timer.kind == .focus ? .mint : timer.kind == .timer ? .cyan : .green
            GeometryReader { geo in
                let ear = max((geo.size.width - gap) / 2, 0), h = geo.size.height
                HStack(spacing: gap) {
                    ZStack {
                        Circle().stroke(.white.opacity(0.15), lineWidth: 2.5)
                        Circle()
                            .trim(from: 0, to: wound ? left : 0)
                            .stroke(tint, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        if timer.isPaused {
                            Image(systemName: "pause.fill").font(.system(size: 6, weight: .bold)).foregroundStyle(.white.opacity(0.7))
                        }
                    }
                    .frame(width: h * 0.44, height: h * 0.44)
                    .frame(width: ear, height: h)

                    Text(FocusTimer.clock(remaining))
                        .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(tint)
                        .contentTransition(reduceMotion ? .opacity : .numericText(countsDown: true))
                        .animation(reduceMotion ? nil : Tokens.Motion.content.animation, value: Int(remaining.rounded(.up)))
                        .frame(width: ear, height: h)
                }
                .opacity(timer.isPaused ? 0.5 : 1)
                .animation(.easeInOut(duration: Tokens.Motion.moodTint.dur), value: tint)
            }
        }
        // The ring winds up once when the timer appears (tokens: ringTrim), then only steps.
        .onAppear { withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.6).delay(Tokens.Motion.contentDelay)) { wound = true } }
    }
}

/// Under the camera while Blink listens. Dictating: a blue light, the time, ✓ to type it and ✕ to drop it. Taking
/// notes: a red light, the time, Pause and Stop (paused, the light greys out and Pause turns into Resume).
struct NotesStrip: View {
    let app: AppModel

    var body: some View {
        let notes = app.noteTaker, dictation = app.dictation
        HStack(spacing: 8) {
            if dictation.isWriting {
                PixelLoader(tint: .blue, size: 14)
                Text(dictation.purpose == .command ? "On it…" : "Writing it…").font(.callout.weight(.medium)).foregroundStyle(.white)
                Spacer(minLength: 4)
            } else if dictation.isListening {
                PixelLoader(tint: .blue, size: 14)
                elapsed(since: dictation.startedAt, label: dictation.purpose == .command ? "Listening" : "Dictating")
                Spacer(minLength: 4)
                Button("Cancel Dictation", systemImage: "xmark") { Task { await app.cancelDictation() } }
                    .help("Drop it (Esc)")
                Button(dictation.purpose == .command ? "Do It" : "Type It", systemImage: "checkmark") { Task { await app.toggleDictation() } }
                    .help(dictation.purpose == .command ? "Do it now (it also starts when you pause)" : "Type what you said where you were typing (fn)")
            } else {
                let paused = notes.isPaused
                PixelLoader(tint: .red, size: 14)
                    .saturation(paused ? 0 : 1)
                    .opacity(paused ? 0.5 : 1)
                elapsed(since: notes.startedAt, label: paused ? "Notes paused" : "Taking notes", shown: paused ? "Paused · " : "")
                Spacer(minLength: 4)
                Button(paused ? "Resume Notes" : "Pause Notes", systemImage: paused ? "play.fill" : "pause.fill") {
                    notes.setPaused(!paused)
                }
                .help(paused ? "Resume the notes" : "Pause: nothing said is written down until you resume")
                Button("Stop and Save Notes", systemImage: "stop.fill") { Task { await app.stopNotes() } }
                    .help("Stop and save the notes")
            }
        }
        .buttonStyle(NotesStripButton())
        .labelStyle(.iconOnly)
        .padding(.horizontal, 14)
        .frame(height: NotchModel.notesStrip, alignment: .top)
        .accessibilityElement(children: .contain)
    }

    /// "0:35" (or "Paused · 0:35"), ticking each second; VoiceOver hears "Taking notes, 0:35".
    private func elapsed(since start: Date?, label: String, shown prefix: String = "") -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let time = MeetingNotes.clock(context.date.timeIntervalSince(start ?? context.date))
            Text(prefix + time)
                .font(.callout.weight(.medium).monospacedDigit())
                .foregroundStyle(.white)
                .accessibilityLabel("\(label), \(time)")
        }
    }
}

/// A small round button on the black notch: white glyph on a faint disc, brighter while pressed.
private struct NotesStripButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 24, height: 24)
            .background(.white.opacity(configuration.isPressed ? 0.3 : 0.15), in: .circle)
            .contentShape(.circle)
    }
}

/// Clipboard history in the notch: search, recent copies, click to copy back (then ⌘V where you want it).
/// ⌃⌥K: search everything from the notch; picking a result opens it in the Blink window.
struct SearchPanel: View {
    let app: AppModel
    let done: () -> Void
    @State private var query = ""
    @State private var selected = 0
    @FocusState private var focused: Bool

    var body: some View {
        let results = app.search(query)
        let current = min(selected, max(results.count - 1, 0))
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.5))
                TextField("Search notes, tasks and reminders", text: $query)
                    .textFieldStyle(.plain)
                    .focused($focused)
                    .onSubmit { if results.indices.contains(current) { open(results[current]) } }
                    .onKeyPress(.downArrow) { selected = min(current + 1, results.count - 1); return .handled }
                    .onKeyPress(.upArrow) { selected = max(current - 1, 0); return .handled }
                    .onChange(of: query) { selected = 0 }
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(.white.opacity(0.08), in: .rect(cornerRadius: 10, style: .continuous))

            if query.trimmingCharacters(in: .whitespaces).isEmpty {
                Text("Type a word from a note, task, reminder or space.").foregroundStyle(.white.opacity(0.55))
            } else if results.isEmpty {
                Text("Nothing matches “\(query)”.").foregroundStyle(.white.opacity(0.55))
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 2) {
                            ForEach(Array(results.enumerated()), id: \.element.id) { index, hit in
                                Button { open(hit) } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: hit.symbol).foregroundStyle(.white.opacity(0.55)).frame(width: 22)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(hit.title).lineLimit(1)
                                            Text(hit.detail).font(.caption).foregroundStyle(.white.opacity(0.45)).lineLimit(1)
                                        }
                                        Spacer(minLength: 8)
                                    }
                                    .padding(.horizontal, 8).padding(.vertical, 6)
                                    .background(index == current ? Color.white.opacity(0.12) : .clear, in: .rect(cornerRadius: 8))
                                    .contentShape(.rect)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("\(hit.title), \(hit.detail)")
                                .id(hit.id)
                            }
                        }
                    }
                    .frame(maxHeight: 190)
                    .onChange(of: current) { if results.indices.contains(current) { proxy.scrollTo(results[current].id) } }
                }
            }
            Text("↑↓ and Return to open in Blink · ⌘K in the window too").font(.caption).foregroundStyle(.white.opacity(0.4))
        }
        .font(.callout)
        .foregroundStyle(.white)
        .padding(.horizontal, 20)
        .onAppear { focused = true }
    }

    /// Closes the notch (which hands focus back), then brings the Blink window forward on the result.
    private func open(_ hit: AppModel.SearchHit) {
        done()
        if let note = hit.noteID { app.focusNoteID = note }
        app.openPage = hit.pageKey
        Task {
            try? await Task.sleep(for: .milliseconds(80)) // after close() handed focus back to the previous app
            app.showWindow()
        }
    }
}

struct ClipboardPanel: View {
    @Environment(\.tabListShrink) private var shrink
    let store: ClipboardStore
    let done: () -> Void
    @State private var query = ""
    @State private var selected = 0
    @FocusState private var focused: Bool
    @AppStorage(ClipboardStore.pausedKey) private var paused = false
    /// Clearing asks twice (a tap, then "Clear All?"): dialogs don't sit well on the notch panel.
    @State private var confirmingClear = false

    var body: some View {
        let items = Array(store.history.search(query).prefix(30))
        let current = min(selected, max(items.count - 1, 0))
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.5))
                TextField(Self.tiles ? "Search Pocket" : "Search clipboard", text: $query)
                    .textFieldStyle(.plain)
                    .focused($focused)
                    .onSubmit { if items.indices.contains(current) { pick(items[current]) } }
                    // ↑ ↓ move through the list, Return copies the highlighted one.
                    .onKeyPress(.downArrow) { selected = min(current + 1, items.count - 1); return .handled }
                    .onKeyPress(.upArrow) { selected = max(current - 1, 0); return .handled }
                    .onKeyPress(.rightArrow) { guard Self.tiles else { return .ignored }; selected = min(current + 1, items.count - 1); return .handled }
                    .onKeyPress(.leftArrow) { guard Self.tiles else { return .ignored }; selected = max(current - 1, 0); return .handled }
                    .onChange(of: query) { selected = 0 }
                if paused { Text("Paused").font(.caption).foregroundStyle(.orange) }
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(.white.opacity(0.08), in: .rect(cornerRadius: 10, style: .continuous))

            if items.isEmpty {
                Text(store.history.items.isEmpty ? "Things you copy appear here. Passwords from password managers are never kept."
                                                 : "Nothing matches.")
                    .foregroundStyle(.white.opacity(0.55))
            } else if Self.tiles {
                // Pocket: a row of tiles, newest first, no times.
                ScrollViewReader { proxy in
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 8) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                                tile(item, selected: index == current).id(item.id)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .scrollIndicators(.never)
                    .frame(height: 98)
                    .onChange(of: current) { if items.indices.contains(current) { withAnimation(.snappy) { proxy.scrollTo(items[current].id) } } }
                }
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 2) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                                row(item)
                                    .background(index == current ? Color.white.opacity(0.12) : .clear, in: .rect(cornerRadius: 8))
                                    .id(item.id)
                            }
                        }
                    }
                    .frame(maxHeight: max(190 - shrink, 80))
                    .onChange(of: current) { if items.indices.contains(current) { proxy.scrollTo(items[current].id) } }
                }
            }
            HStack {
                Text(Self.tiles ? "←→ and Return, click, or drag into any app" : "↑↓ and Return, click, or drag into any app").font(.caption).foregroundStyle(.white.opacity(0.4))
                Spacer()
                Button(paused ? "Resume" : "Pause") { paused.toggle() }.buttonStyle(.plain).font(.caption)
                Button(confirmingClear ? "Clear All?" : "Clear History") {
                    if confirmingClear { store.clear(); confirmingClear = false } else { confirmingClear = true }
                }
                .buttonStyle(.plain).font(.caption.weight(confirmingClear ? .semibold : .regular)).foregroundStyle(.orange)
                .task(id: confirmingClear) {
                    guard confirmingClear else { return }
                    try? await Task.sleep(for: .seconds(3))
                    confirmingClear = false
                }
            }
        }
        .font(.callout)
        .foregroundStyle(.white)
        .padding(.horizontal, 20)
        .onAppear { focused = true }
    }

    /// The notch edition shows Pocket as tiles in a row; the owner's Blink keeps the list.
    private static var tiles: Bool { AppModel.isNotchEdition }

    private func tile(_ item: ClipItem, selected: Bool) -> some View {
        VStack(spacing: 5) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.08))
                if item.kind == .image, let data = item.image, let image = NSImage(data: data) {
                    Image(nsImage: image).resizable().scaledToFill()
                        .frame(width: 84, height: 72).clipShape(.rect(cornerRadius: 12, style: .continuous))
                } else if item.kind == .file, let path = item.files?.first {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().scaledToFit().frame(width: 44, height: 44)
                } else {
                    Text(item.text.trimmingCharacters(in: .whitespacesAndNewlines))
                        .font(.caption2).foregroundStyle(.white.opacity(0.8))
                        .lineLimit(4).multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(8)
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: item.kind == .link ? "link" : "text.alignleft")
                                .font(.caption2).foregroundStyle(.white.opacity(0.4)).padding(6)
                        }
                }
            }
            .frame(width: 84, height: 72)
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(.white.opacity(selected ? 0.7 : 0), lineWidth: 2)
            }
            Text(item.kind == .link ? "Link" : item.kind == .text ? "Text" : item.text)
                .font(.caption2).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                .frame(width: 84)
        }
        .contentShape(.rect)
        .onTapGesture { pick(item) }
        .onDrag { store.dragItem(item) }
        .contextMenu { Button("Remove", role: .destructive) { store.remove(item) } }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel(item.kind == .image ? "Image, \(item.text)" : item.text)
        .accessibilityHint("Copies it back to the clipboard. You can also drag it into any app.")
        .accessibilityAction { pick(item) }
    }

    private func row(_ item: ClipItem) -> some View {
        // Not a Button: a button swallows the mouse-down, so the row could never be dragged out.
        HStack(spacing: 10) {
                if item.kind == .image, let data = item.image, let image = NSImage(data: data) {
                    Image(nsImage: image).resizable().scaledToFill()
                        .frame(width: 34, height: 24).clipShape(.rect(cornerRadius: 4))
                } else if item.kind == .file, let path = item.files?.first {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().scaledToFit().frame(width: 34, height: 24)
                } else {
                    Image(systemName: item.kind == .link ? "link" : item.rich != nil ? "doc.richtext" : "doc.plaintext")
                        .foregroundStyle(.white.opacity(0.5)).frame(width: 34)
                }
                Text(item.text.replacingOccurrences(of: "\n", with: " "))
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(item.copiedAt, format: .relative(presentation: .numeric))
                    .font(.caption).foregroundStyle(.white.opacity(0.4))
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
            .contentShape(.rect)
        .onTapGesture { pick(item) }
        .onDrag { store.dragItem(item) }
        .contextMenu { Button("Remove", role: .destructive) { store.remove(item) } }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(item.kind == .image ? "Image, \(item.text)" : item.text)
        .accessibilityHint("Copies it back to the clipboard. You can also drag it into any app.")
        .accessibilityAction { pick(item) }
    }

    private func pick(_ item: ClipItem) {
        store.copy(item)
        done() // focus goes back to the app you were in; press ⌘V there
    }
}

/// Quick starts at the bottom of the glance: Focus 25 and a few timers.
struct TimerQuickStarts: View {
    let app: AppModel

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "timer").foregroundStyle(.white.opacity(0.5))
            chip("Focus 25") { app.startFocus() }
            ForEach([5, 15], id: \.self) { m in chip("\(m) min") { app.startTimer(minutes: Double(m)) } }
        }
        .font(.caption)
    }

    private func chip(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(.plain)
            .padding(.horizontal, 9).padding(.vertical, 4)
            .background(.white.opacity(0.1), in: .capsule)
            .foregroundStyle(.white)
    }
}

/// The open notch while a timer runs: a big countdown, its progress, and Pause / +5 / Stop.
/// When one ends: "Focus done. Take 5?" with Start break / Skip.
struct TimerCard: View {
    let app: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let timer = app.timer {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let now = context.date
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(timer.label).font(.callout).foregroundStyle(.white.opacity(0.6))
                            if timer.kind == .focus || timer.kind == .shortBreak || timer.kind == .longBreak {
                                Text("Round \(timer.round % 4 + 1) of 4").font(.caption).foregroundStyle(.white.opacity(0.4))
                            }
                            Spacer()
                            if timer.isPaused { Text("Paused").font(.caption).foregroundStyle(.orange) }
                        }
                        Text(FocusTimer.clock(timer.remaining(now: now)))
                            .font(.system(size: 40, weight: .semibold, design: .rounded).monospacedDigit())
                            .contentTransition(.numericText(countsDown: true))
                        ProgressView(value: timer.progress(now: now))
                            .tint(timer.kind == .focus ? .mint : .green)
                    }
                }
                HStack(spacing: 8) {
                    if timer.isPaused {
                        Button("Resume") { app.resumeTimer() }.buttonStyle(.borderedProminent)
                    } else {
                        Button("Pause") { app.pauseTimer() }.buttonStyle(.borderedProminent)
                    }
                    Button("+5 min") { app.addToTimer(minutes: 5) }
                    Button("Stop", role: .destructive) { app.stopTimer() }
                }
                .controlSize(.small)
            } else if let done = app.finishedTimer {
                Text(done.kind == .focus ? "Focus done" : done.kind == .timer ? "Time's up" : "Break's over")
                    .font(.title3.weight(.semibold))
                Text(done.kind == .focus ? "Nice work. Take \((done.next(now: .now)?.duration ?? 300) / 60, specifier: "%.0f") minutes?"
                     : done.kind == .timer ? "Your \(Int(done.duration / 60))-minute timer has finished."
                     : "Ready for another 25 minutes?")
                    .foregroundStyle(.white.opacity(0.7))
                HStack(spacing: 8) {
                    switch done.kind {
                    case .focus: Button("Start Break") { app.startNextPhase() }.buttonStyle(.borderedProminent)
                    case .shortBreak, .longBreak: Button("Start Focus") { app.startNextPhase() }.buttonStyle(.borderedProminent)
                    case .timer: Button("+5 min") { app.startTimer(minutes: 5) }.buttonStyle(.borderedProminent)
                    }
                    Button(done.kind == .timer ? "Done" : "Skip") { app.dismissFinishedTimer() }
                }
                .controlSize(.small)
            }
        }
        .font(.callout)
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
    }
}

/// The evening check-in (§9.4): what got done today, tomorrow at a glance, today's unanswered habits, unscheduled tasks,
/// then Plan with Blink or All set.
struct EveningView: View {
    let app: AppModel
    let plan: () -> Void

    var body: some View {
        let habits = app.habits.filter { app.isScheduledToday($0) && app.answerToday($0) == nil }
        let unscheduled = Array(app.openTasks.filter { $0.dueAt == nil }.prefix(3))
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Today").font(.title3.weight(.semibold))
                Text(app.recap.line).foregroundStyle(.white.opacity(0.6))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Tomorrow, \(app.tomorrow.formatted(.dateTime.weekday(.wide).day().month()))")
                    .font(.title3.weight(.semibold))
                Text(app.agenda.dayLine(for: app.tomorrow)).foregroundStyle(.white.opacity(0.6))
            }
            ForEach(habits) { habit in
                HStack {
                    Text(habit.name).lineLimit(1)
                    Spacer()
                    Button("Done") { Task { await app.answer(habit, .done) } }.buttonStyle(.borderedProminent)
                    Button("Skip") { Task { await app.answer(habit, .skipped) } }
                }
                .controlSize(.small)
            }
            if !unscheduled.isEmpty {
                Text("No time yet: " + unscheduled.map(\.title).joined(separator: ", "))
                    .font(.callout)
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(2)
            }
            let unfinished = app.unfinishedToday.tasks.count + app.unfinishedToday.reminders.count
            HStack {
                Button(action: plan) { Label("Plan with Blink", systemImage: "moon.stars") }
                    .buttonStyle(.borderedProminent)
                if unfinished > 0 {
                    Button(unfinished == 1 ? "Move 1 to Tomorrow" : "Move \(unfinished) to Tomorrow") {
                        Task { await app.moveUnfinishedToTomorrow() }
                    }
                    .help("Today's unfinished tasks and reminders move to tomorrow, same time (or 9:00). You can undo.")
                }
                Button("All set") { app.finishEvening() }
            }
            .controlSize(.small)
        }
        .font(.callout)
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
    }
}

/// One Ask-First card: the question, a preview line, the verb button (⌘⏎) and Dismiss (§6, §36.2).
struct CardView: View {
    let action: BlinkAction
    let count: Int
    let problem: String?
    let app: AppModel
    @State private var working = false

    private var symbol: String {
        switch action.risk {
        case .green: "checkmark.circle"
        case .amber: "clock.badge.checkmark"
        case .red: "touchid"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: symbol).foregroundStyle(.orange) // mood.attention: needs you
                Text(action.title).font(.headline).lineLimit(2)
                Spacer(minLength: 4)
                if count > 1 { Text("1 of \(count)").font(.caption).foregroundStyle(.secondary) }
            }
            if let summary = action.payload.summary {
                Text(summary).foregroundStyle(.secondary).lineLimit(1) // adapts: notch (white) or window
            }
            if let problem {
                Text(problem).font(.caption).foregroundStyle(.orange)
            }
            HStack(spacing: 8) {
                Button {
                    Task { working = true; await app.approve(action); working = false }
                } label: {
                    Text(action.payload.verb ?? "Approve")
                }
                .buttonStyle(.borderedProminent)
                .help("⌘⏎")
                Button("Dismiss") { Task { await app.dismiss(action) } }
                    .buttonStyle(.bordered)
            }
            .controlSize(.small)
            .disabled(working)
        }
    }
}

/// A small grid of lights that ripples while Blink works, the notch's "Thinking" mark (calmer than a glow, readable at a
/// glance). Still under Reduce Motion: a steady pattern.
struct PixelLoader: View {
    var tint: Color = .blue
    var size: CGFloat = 16
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.09, paused: reduceMotion)) { context in
            let t = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate * 6
            let cell = size / 4
            Canvas { gc, _ in
                for row in 0..<4 {
                    for col in 0..<4 {
                        // A wave that travels diagonally across the 4×4 grid.
                        let phase = sin(t - Double(row + col) * 0.9)
                        let alpha = reduceMotion ? ((row + col) % 2 == 0 ? 0.9 : 0.35) : 0.25 + 0.75 * max(0, phase)
                        let rect = CGRect(x: Double(col) * cell + 0.6, y: Double(row) * cell + 0.6, width: cell - 1.2, height: cell - 1.2)
                        gc.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(tint.opacity(alpha)))
                    }
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
#endif
