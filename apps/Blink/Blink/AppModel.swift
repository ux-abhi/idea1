// © Pexilim
import AuthenticationServices
import BlinkKit
import EventKit
import Foundation
import os
import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
import ImageIO
import LinkPresentation
import PDFKit
#endif

/// First run → sign in → home, plus the app lock.
@Observable
final class AppModel {
    enum Screen: Equatable { case loading, connect, signIn, home }
    enum Status: Equatable { case checking, connected, unreachable }

    private(set) var screen: Screen = .loading

    /// Which server keys work ("ok", "missing", "rejected"), checked once per launch; nil until known.
    private(set) var keyStatus: [String: String]?

    func loadKeyStatus() async {
        guard let server, email != nil, let status = try? await server.connections() else { return }
        keyStatus = status
        await routeModels()
    }

    /// Settings › Connections checked the keys itself: share the answer, so setup prompts update at once.
    func updateKeyStatus(_ status: [String: String]) {
        keyStatus = status
        Task { await routeModels() }
    }

    /// Blink's model router. Features the owner left on Automatic get the model their task wants from what's connected
    /// (Settings › AI › Quality: the strongest for writing and planning, the fastest for voice and quick edits); a model
    /// the owner picked stays, unless its key is gone, when it moves to one that works. One notice says what changed.
    /// Needs both answers in: the keys and the choices.
    private func routeModels() async {
        guard let keyStatus, capsLoaded else { return }
        var changed: [String] = []
        for feature in ["chat", "voice", "text"] {
            if feature == "chat" && onDevicePicked { continue } // the owner chose on-device chat: no key needed, keep it
            let available = AIModel.available(for: feature, keys: keyStatus).map(\.id)
            let saved = modelPrefs[feature] ?? (feature == "voice" || feature == "text" ? AIModel.voiceDefaultID : AIModel.defaultID)
            let target: AIModel?
            if pickedModels.contains(feature) {
                target = available.contains(saved) ? nil : AIModel.fallback(for: feature, keys: keyStatus)
            } else {
                target = AIModel.recommended(for: feature, keys: keyStatus, quality: modelQuality)
            }
            guard let target, target.id != saved else { continue }
            await setModel(target.id, for: feature, byOwner: false)
            guard modelPrefs[feature] == target.id else { continue } // not saved (offline): say nothing, try next launch
            changed.append("\(Self.featureNames[feature] ?? feature): \(target.shortName)")
        }
        if !changed.isEmpty { announce("Models now: \(changed.joined(separator: ", ")). Change them in Settings › AI.") }
    }

    static let featureNames = ["chat": "Chat", "voice": "Voice", "text": "Quick edits"]

    /// Settings › AI › Quality, kept with the model choices on the server.
    var modelQuality: AIModel.Quality { AIModel.Quality(rawValue: modelPrefs["quality"] ?? "") ?? .best }
    /// Features whose model the owner chose by hand (the router leaves them alone).
    var pickedModels: Set<String> { Set((modelPrefs["picked"] ?? "").split(separator: ",").map(String.init)) }

    func setModelQuality(_ quality: AIModel.Quality) async {
        await savePrefs { $0["quality"] = quality.rawValue }
        await routeModels()
    }

    /// Back to Automatic for one feature: Blink picks its model again.
    func setModelAutomatic(_ feature: String) async {
        if feature == "chat" { onDevicePicked = false }
        let picked = pickedModels.subtracting([feature]).sorted().joined(separator: ",") // read before the write below
        await savePrefs { $0["picked"] = picked }
        await routeModels()
    }

    /// Changes the saved choices in one write; puts them back if the server didn't take it.
    private func savePrefs(_ change: (inout [String: String]) -> Void) async {
        guard let server else { return }
        let before = modelPrefs
        change(&modelPrefs)
        do {
            try await server.setModelPrefs(modelPrefs)
            modelProblem = nil
        } catch {
            modelPrefs = before
            modelProblem = "Couldn't change the model. Check your connection and try again."
        }
    }

    /// Opens Settings from anywhere (the notch, a prompt), captured from the window's scene; works with it closed too.
    var settingsOpener: (() -> Void)?
    /// Notch edition: shows the black setup window (sign-in, calendars, AI, shortcuts), opened by the app delegate.
    var onboardingOpener: (() -> Void)?
    /// Settings shown as a sheet in the Blink window: a separate Settings window jumps to another desktop when the
    /// window is full screen.
    var settingsInWindow = false
    /// Opens a new Blink window when the last one was closed (SwiftUI's openWindow, captured by RootView).
    var windowOpener: (() -> Void)?
    /// The notch's own actions, for the tour's Try It buttons (set when the notch starts).
    enum NotchAction { case open, chat, clipboard }
    var notchAction: ((NotchAction) -> Void)?

    /// What's still to set up, in order (Today shows the ring; pages show their own step where it's needed).
    var setupSteps: [SetupStep] {
        SetupStep.all(keys: keyStatus, calendarGranted: calendarAccess == .granted, voicePage: voice.page,
                      mailConnected: mailStates.contains { $0.lastError == nil }, hasAccount: !accounts.isEmpty,
                      hasHabit: !habits.isEmpty, onDeviceAI: OnDeviceChat.problem == nil,
                      without: Set([has(.mail) ? nil : SetupStep.ID.mail, has(.money) ? nil : .money].compactMap { $0 }))
    }

    /// Off by default: the notch hides from screenshots, recordings and screen sharing (§36.1). On for demo videos.
    /// Blink for Users shows the notch in screenshots unless turned off (people share it); the owner's Blink hides it (§36.1).
    var notchInRecordings = UserDefaults.standard.object(forKey: "notch.inRecordings") as? Bool ?? AppModel.isNotchEdition {
        didSet { UserDefaults.standard.set(notchInRecordings, forKey: "notch.inRecordings") }
    }


    // MARK: The login Blink makes on a server it sets up (no password to invent; see SetupLogin)

    func setupLogin() throws -> (email: String, password: String) { try SetupLogin.make(in: keychain) }
    var savedLogin: (email: String, password: String)? { SetupLogin.saved(in: keychain) }
    func saveLogin(email: String, password: String, host: String?) throws {
        try SetupLogin.save(email: email, password: password, host: host, in: keychain)
    }
    /// The server the saved login is for; Blink signs in by itself only there.
    var savedLoginHost: String? { SetupLogin.savedHost(in: keychain) }
    /// The owner pressed Sign Out: the Sign in screen then waits for them instead of signing straight back in (kept
    /// across relaunches, so signing out sticks).
    private(set) var signedOutOnPurpose = UserDefaults.standard.bool(forKey: "signedOutOnPurpose") {
        didSet { UserDefaults.standard.set(signedOutOnPurpose, forKey: "signedOutOnPurpose") }
    }

    /// The server's Supabase project when the free plan paused it (HTTP 540 after a week unused); nil otherwise.
    private(set) var pausedProject: String?

    /// Once, after setup: the notch shows the three shortcuts, one after another.
    func showShortcutTips() {
        #if os(macOS)
        guard !UserDefaults.standard.bool(forKey: "tips.shortcuts") else { return }
        UserDefaults.standard.set(true, forKey: "tips.shortcuts")
        Task {
            for tip in ["⌃⌥Space: ask Blink anything, right here", "⌃⌥V: everything you copied today", "⌃⌥K: find any note, task or reminder"] {
                announce(tip)
                try? await Task.sleep(for: .seconds(7))
            }
        }
        #endif
    }

    /// True when no AI key works: chat and drafts can't run until one is added.
    var aiKeyMissing: Bool { setupSteps.first { $0.id == .aiKey }?.done == false }

    /// True when the connected server runs an older Blink server package than this app carries (after an app update),
    /// so Today and Settings offer Update Server. A server from before the package record counts as behind.
    private(set) var serverBehind = false

    func checkServerPackage() async {
        // Only servers on Supabase can be updated by Blink; others never get a package record, so never a banner.
        // Pexilim updates Blink Cloud itself; its people can't read server_info and never see the banner.
        guard let server, !onCloud, BlinkServer.projectRef(server.config.url) != nil, let bundled = ServerInstaller.packageID else { return }
        do {
            serverBehind = try await server.serverPackage() != bundled // no record yet (an older server) counts as behind
        } catch {
            // Offline or another problem: say nothing rather than guess.
        }
    }

    /// Brings the Blink window forward, or opens it again if it was closed.
    func showWindow() {
        #if os(macOS)
        NSApp.unhide(nil)
        NSApp.activate()
        // The main window only (WindowGroup id "main"), never the Keyboard Shortcuts window. A closed window stays in
        // NSApp.windows but can't be shown again, so only an open or minimised one is reused.
        if let window = NSApp.windows.first(where: { $0.canBecomeMain && $0.identifier?.rawValue.hasPrefix("main") == true
                                                     && ($0.isVisible || $0.isMiniaturized) }) {
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
        } else {
            windowOpener?()
        }
        #endif
    }

    /// Goes where a setup step is fixed: a Settings tab or a window page.
    func go(to destination: String) {
        if destination.hasPrefix("settings:") { openSettings(String(destination.dropFirst(9))) }
        else {
            #if os(macOS)
            showWindow()
            #endif
            openPage = destination
        }
    }

    /// Opens Settings at a tab ("general", "usage", "connections"…), bringing Blink forward.
    func openSettings(_ tab: String? = nil) {
        if let tab { UserDefaults.standard.set(tab, forKey: "settings.tab") }
        if Self.isNotchEdition { settingsOpener?(); return } // its own window, opened by the app delegate
        #if os(macOS)
        showWindow()
        // The sheet lives on the main window, which shows only when unlocked and set up; otherwise the Settings window.
        if !locked, screen == .home, UserDefaults.standard.bool(forKey: "onboarding.done") { settingsInWindow = true; return }
        #endif
        settingsOpener?()
    }
    private(set) var server: BlinkServer?
    private(set) var email: String?
    private(set) var status: Status = .checking
    private(set) var lastSync: Date? = {
        let saved = UserDefaults.standard.object(forKey: "lastSync") as? Date
        // Installs from before onboarding existed have synced already: don't walk them through it.
        if saved != nil, UserDefaults.standard.object(forKey: "onboarding.done") == nil {
            for key in ["onboarding.done", "onboarding.welcomed", "onboarding.calendarSeen", "onboarding.googleSeen", "onboarding.aiSeen"] { UserDefaults.standard.set(true, forKey: key) }
        }
        return saved
    }()
    /// Shown above the sign-in form, e.g. after the server ended the session.
    private(set) var signInNotice: String?

    private(set) var refreshing = false
    /// Goes up at every sign-out, so a sync that started for the previous account can tell its results are stale.
    private var session = 0
    /// A stale sync finished while the current one ran: run once more when it's done.
    private var resyncAfter = false

    /// Ask-First cards waiting for the user (§6).
    private(set) var pending: [BlinkAction] = []
    private(set) var actionProblem: String?
    /// Decided actions, newest first (Activity).
    private(set) var activity: [BlinkAction] = []

    /// Notes and tasks. Edits apply here at once; `unsaved` holds ids whose latest edit hasn't reached the server.
    private(set) var items: [BlinkItem] = [] {
        // The notch edition has no server: every change is written to this Mac at once.
        didSet { if Self.isNotchEdition, !Self.showingSample, items != oldValue { saveLocalItems() } }
    }
    private var unsaved: Set<String> = []
    private var onServer: Set<String> = []
    private(set) var saveProblem: String?
    /// A note to open when the Notes screen appears (from Today's Note button).
    var focusNoteID: String?
    /// The note open on the Notes page, so the Blink panel can offer help with it.
    var openNoteID: String?

    private(set) var habits: [Habit] = [] {
        didSet { if habits != oldValue { saveLocalHabits() } }
    }
    /// habit id → habit day ("yyyy-MM-dd") → answer.
    private(set) var habitAnswers: [String: [String: HabitAnswer]] = [:] {
        didSet { if habitAnswers != oldValue { saveLocalHabits() } }
    }
    /// True while the saved habits are read in, so a half-loaded state is never written back.
    private var restoringHabits = false

    /// The notch edition has no server: habits and answers are written to this Mac at once.
    private func saveLocalHabits() {
        guard Self.isNotchEdition, !Self.showingSample, !restoringHabits else { return }
        do {
            try LocalHabits(habits: habits, answers: habitAnswers).save()
            if saveProblem == LocalFile.problem { saveProblem = nil }
        } catch {
            saveProblem = LocalFile.problem
        }
    }
    /// This week's goals (Habits & Goals); empty on a server without them yet.
    private(set) var weeklyGoals: [WeeklyGoal] = []
    /// "Plan my week" asked for (from the notch, or the button): the Habits & Goals page opens its sheet.
    var planningWeek = false
    var thisWeek: String { WeekPlan.weekStart(of: habitToday) }
    private(set) var wake = (hour: 7, minute: 0)
    private(set) var evening = (hour: 21, minute: 30)
    private(set) var lastEvening: Date? = UserDefaults.standard.object(forKey: "lastEvening") as? Date
    /// Bumped when the owner finishes the evening check-in; the notch goes Sleepy.
    private(set) var eveningsDone = 0
    /// Bumped when an answer reaches a 7 / 30 / 100-day streak; the notch celebrates.
    private(set) var celebrations = 0

    /// The chat with Blink. shortcut: the last 20 turns are kept in plain form in the app's container on this Mac (FileVault
    /// protects it at rest); encrypt with a Keychain key, or sync it, when Chat history (§36.2) or the iPhone app needs it.
    private(set) var chat: [BlinkServer.ChatTurn] = AppModel.savedChat() {
        didSet { Self.saveChat(chat) }
    }

    /// The last 20 turns stay on this Mac across restarts (never sent anywhere but the chat function).
    private static func savedChat() -> [BlinkServer.ChatTurn] {
        UserDefaults.standard.data(forKey: "chat").flatMap { try? JSONDecoder().decode([BlinkServer.ChatTurn].self, from: $0) } ?? []
    }

    private static func saveChat(_ chat: [BlinkServer.ChatTurn]) {
        UserDefaults.standard.set(try? JSONEncoder().encode(Array(chat.suffix(20))), forKey: "chat")
    }
    private(set) var thinking = false
    /// The answer so far while it streams in; it joins `chat` once finished (so history isn't saved on every word).
    private(set) var streaming: String?

    /// The running Pomodoro phase or timer; kept on disk so it survives a restart.
    private(set) var timer: FocusTimer? = AppModel.savedTimer() {
        didSet { saveTimer() }
    }
    /// A phase that just ended, waiting for "Start break" / "Skip".
    private(set) var finishedTimer: FocusTimer?
    /// Bumped when a timer ends; the notch opens.
    private(set) var timersEnded = 0
    private var timerWatch: Task<Void, Never>?

    /// Today and the next days, minus meetings the owner marked done (those stay in the calendar and on the server).
    private(set) var agenda = Agenda.empty
    /// Every event as the calendar has it; `agenda` shows these minus `doneMeetings`.
    private(set) var calendarEvents: [AgendaEvent] = []
    /// Meetings marked done in the notch (event ids, which include the start time), on this Mac only.
    private(set) var doneMeetings = Set(UserDefaults.standard.stringArray(forKey: "meetings.done") ?? [])
    private(set) var calendarAccess = CalendarReader.access
    private let calendarReader = CalendarReader()
    #if os(macOS)
    /// Meeting notes on this Mac ("take notes" / "stop notes").
    let noteTaker = MeetingRecorder()
    /// Dictation into any app (fn twice, or its shortcut).
    let dictation = Dictation()
    #endif
    private var watchingCalendar = false
    private var reloading = false
    private var reloadAgain = false

    /// Locked at launch only once setup is done: a brand-new install has nothing to protect, and Touch ID before the
    /// welcome screen would be a strange first sight.
    private(set) var locked = !AppModel.isNotchEdition && UserDefaults.standard.bool(forKey: "onboarding.done")
    private var awaySince: Date?
    /// The unlock prompt opens by itself once per lock; the prompt itself makes the scene inactive and active again.
    private var promptPending = true

    private let keychain = Keychain(service: Bundle.main.bundleIdentifier ?? "blink")

    // MARK: Server and account

    /// Blink for Users (ADR-0007): the notch is the app, nothing goes to a server.
    static var isNotchEdition: Bool {
        #if NOTCH_EDITION
        true
        #else
        false
        #endif
    }

    /// Notch edition (ADR-0007 amended): a Blink Cloud account that only says who uses Blink. Never set as `server`,
    /// so nothing else (notes, chat, sync) reaches Blink Cloud.
    private(set) var cloudAccount: BlinkServer?
    /// The signed-in Apple account's email (or Apple's private relay address); nil when signed out.
    private(set) var accountEmail: String?

    #if os(macOS)
    // MARK: Apple Notes (notch edition)

    /// Blink note id → its note in Apple Notes.
    private(set) var noteLinks: [String: String] = UserDefaults.standard.dictionary(forKey: "notes.appleLinks") as? [String: String] ?? [:] {
        didSet { UserDefaults.standard.set(noteLinks, forKey: "notes.appleLinks") }
    }
    /// Set when Notes can't be reached (not allowed): notes then stay on this Mac, and the Notes tab says how to fix it.
    private(set) var appleNotesProblem: String?
    private var notePushes: [String: Task<Void, Never>] = [:]
    private var syncingNotes = false

    /// Reads the Blink folder in Notes and brings both sides together; pushes notes Notes doesn't have yet.
    func syncAppleNotes() async {
        guard Self.isNotchEdition, !Self.showingSample, !syncingNotes else { return }
        syncingNotes = true
        defer { syncingNotes = false }
        do {
            let apple = try await AppleNotes.list()
            let merged = NotesMerge.merge(local: notes, links: noteLinks, apple: apple)
            items = items.filter { $0.type != .note } + merged.notes
            noteLinks = merged.links
            appleNotesProblem = nil
            for id in merged.toPush { await pushNote(id) }
        } catch let problem as AppleNotes.Problem {
            appleNotesProblem = problem.notAllowed
                ? "Notes stay on this Mac until you allow Blink to use Notes in System Settings › Privacy & Security › Automation."
                : "Couldn't reach Apple Notes, so notes stay on this Mac for now."
        } catch {}
    }

    /// Writes a note to Notes a moment after typing stops, so each keystroke isn't a write.
    private func pushNoteSoon(_ id: String) {
        guard Self.isNotchEdition, !Self.showingSample else { return }
        notePushes[id]?.cancel()
        notePushes[id] = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            await self?.pushNote(id)
        }
    }

    private func pushNote(_ id: String) async {
        guard let note = items.first(where: { $0.id == id && $0.type == .note }) else { return }
        do {
            if let appleID = noteLinks[id], try await AppleNotes.update(id: appleID, title: note.title, body: note.body) { return }
            noteLinks[id] = try await AppleNotes.create(title: note.title, body: note.body) // new, or gone from Notes: made again
            appleNotesProblem = nil
        } catch let problem as AppleNotes.Problem {
            if problem.notAllowed { appleNotesProblem = "Notes stay on this Mac until you allow Blink to use Notes in System Settings › Privacy & Security › Automation." }
        } catch {}
    }
    #endif

    /// Notch edition chat: Groq with the user's key, else Apple's on-device model; nothing goes through a server.
    private func askOnThisMac(_ message: String, context: String?) async {
        let history = chat
        chat.append(.init(role: .user, text: message))
        quickReplies = []
        thinking = true
        defer { thinking = false; streaming = nil }
        streaming = ""
        let work = Task { () -> String in
            if let key = GroqKey.current {
                return await GroqChat.answer(message, history: history, context: context, about: self, key: key) { self.streaming = $0 }
            } else if OnDeviceChat.problem == nil {
                return await OnDeviceChat.answer(message, history: history, context: context, about: self) { self.streaming = $0 }
            }
            return "Add your free Groq key in Settings › AI, or turn on Apple Intelligence, and I can answer."
        }
        askWork = work
        let reply = await work.value
        askWork = nil
        chat.append(.init(role: .assistant, text: work.isCancelled ? "Stopped." : reply))
    }

    /// The answer being worked out on this Mac or at Groq, so Stop can cancel it.
    private var askWork: Task<String, Never>?
    func stopAsk() { askWork?.cancel() }

    /// Notch edition: nothing of Blink shows until someone signs in (the eyes stay, and lead to Settings › Account).
    var needsAccount: Bool { Self.isNotchEdition && accountEmail == nil && !Self.showingSample }

    /// Debug screenshots with made-up content (SampleData): nothing is saved while it shows.
    static var showingSample: Bool {
        #if DEBUG && os(macOS)
        SampleData.set != nil
        #else
        false
        #endif
    }

    /// The setup window, for everything that's tried before signing in.
    func askToSignIn() { onboardingOpener?() }

    func signOutOfAccount() async {
        await cloudAccount?.signOut()
        accountEmail = nil
    }

    func load() async {
        guard screen == .loading else { return }
        if Self.isNotchEdition {
            if let cloud = Self.cloud, let config = try? ServerConfig.validate(url: cloud.url, key: cloud.key) {
                cloudAccount = BlinkServer(config: config, keychain: keychain) // its saved session signs back in by itself
                accountEmail = cloudAccount?.savedEmail
            }
            #if DEBUG && os(macOS)
            if let sample = SampleData.set {
                items = SampleData.items(sample)
                (habits, habitAnswers) = SampleData.habits(sample)
                agenda = SampleData.agenda
                screen = .home
                return
            }
            #endif
            items = LocalItems.load()
            let saved = LocalHabits.load()
            restoringHabits = true
            (habits, habitAnswers) = (saved.habits, saved.answers)
            restoringHabits = false
            screen = .home
            #if os(macOS)
            googleAccount = GoogleCalendar.email
            Task { await syncAppleNotes() }
            #endif
            if calendarAccess == .granted { await startCalendar() }
            #if os(macOS)
            // Google sends no change notice to the Mac: read it again every 10 minutes while connected.
            // shortcut: polling, at most 144 small reads a day; switch to Google's push channel if that ever matters.
            Task { [weak self] in
                while let self {
                    if self.googleAccount != nil { await self.reloadAgenda() }
                    try? await Task.sleep(for: .seconds(600))
                }
            }
            #endif
            watchTimer()
            return
        }
        #if DEBUG
        // Testing the first run: open Blink with `--args -BlinkRestartSetup`.
        if ProcessInfo.processInfo.arguments.contains("-BlinkRestartSetup") {
            await BlinkServer.forget(keychain: keychain)
            for key in ["onboarding.welcomed", "onboarding.calendarSeen", "onboarding.googleSeen", "onboarding.aiSeen", "tour.v1.done"] { UserDefaults.standard.removeObject(forKey: key) }
            UserDefaults.standard.set(false, forKey: "onboarding.done")
        }
        #endif
        if let saved = await BlinkServer.restore(keychain: keychain) {
            server = saved.server
            email = saved.email
            screen = email == nil ? .signIn : .home
        } else {
            screen = .connect
        }
        if calendarAccess == .granted { await startCalendar() }
        watchTimer() // a timer that ran while Blink was closed ends now or keeps going
    }

    func connect(url: String, key: String) async throws(ServerConfig.Problem) {
        let config = try ServerConfig.validate(url: url, key: key)
        // shortcut: a failed Keychain write only means the next launch asks for the server again; handle it when QR pairing (§36.5) replaces this screen.
        try? await BlinkServer.save(config, keychain: keychain)
        server = BlinkServer(config: config, keychain: keychain)
        signInNotice = nil
        screen = .signIn
    }

    /// Sign out, forget the server on this device and show the first-run setup again. Nothing on the server changes.
    func restartSetup() async {
        await signOut()
        await useDifferentServer()
        for key in ["onboarding.done", "onboarding.welcomed", "onboarding.calendarSeen", "onboarding.googleSeen", "onboarding.aiSeen", "tour.v1.done"] {
            UserDefaults.standard.removeObject(forKey: key)
        }
        UserDefaults.standard.set(false, forKey: "onboarding.done") // so the "already synced" migration doesn't skip it
    }

    func useDifferentServer() async {
        await BlinkServer.forget(keychain: keychain)
        server = nil
        screen = .connect
    }

    /// The server this Mac used before (Restart Setup, a switch), for "Reconnect" on the server step.
    var previousServer: ServerConfig? { BlinkServer.previous(keychain: keychain) }

    /// Shown on the Sign in screen (e.g. when one-click setup finished but its sign-in didn't).
    func noteSignIn(_ message: String) { signInNotice = message }

    /// Blink Cloud, from the build (Local.xcconfig); nil hides the choice.
    static var cloud: (url: String, key: String)? {
        let url = Bundle.main.object(forInfoDictionaryKey: "BlinkCloudURL") as? String ?? ""
        let key = Bundle.main.object(forInfoDictionaryKey: "BlinkCloudKey") as? String ?? ""
        return url.hasPrefix("https://") && !key.isEmpty ? (url, key) : nil
    }

    /// This Mac uses Blink Cloud rather than its own server.
    var onCloud: Bool {
        guard let cloud = Self.cloud, let server else { return false }
        return server.config.url.host() == URL(string: cloud.url)?.host()
    }

    // shortcut: own server counts as Pro; Blink Cloud is Pro for the trial, then Free, decided on this Mac from the
    // account's sign-up date. Read the plan from the server once the Paddle subscription lands.
    var isPro: Bool { !onCloud || previewPro || trialDaysLeft > 0 }

    /// Days left of the 7-day Pro trial on Blink Cloud (ProTrial); 0 on an own server or once it's over.
    var trialDaysLeft: Int {
        guard onCloud, let created = server?.accountCreated else { return 0 }
        return ProTrial.daysLeft(accountCreated: created)
    }

    /// Development builds can try Pro on Blink Cloud (Settings › Account) before payment exists; release builds never.
    var previewPro: Bool = {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "pro.preview")
        #else
        false
        #endif
    }() {
        didSet { UserDefaults.standard.set(previewPro, forKey: "pro.preview") }
    }

    /// Whether this person has a part of Blink (ADR-0006): Pro parts with Pro, removed parts never.
    func has(_ feature: Feature) -> Bool { feature.isOn(pro: isPro) }

    /// Blink Cloud sign-in or sign-up (Apple; Google and the emailed code are hidden). Returns a sentence to show when it fails.
    func cloudSignIn(_ attempt: (BlinkServer) async throws -> String) async -> String? {
        guard let server = Self.isNotchEdition ? cloudAccount : server else { return nil }
        do {
            let account = try await attempt(server)
            if Self.isNotchEdition { accountEmail = account; return nil } // the account says who uses Blink, nothing else
            Self.noteSignedIn(account)
            email = account
            signInNotice = nil
            signedOutOnPurpose = false
            screen = .home // Home checks in when it appears, which creates the profile on a first sign-in
            return nil
        } catch let problem as GoogleSignIn.Problem {
            return problem.message
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            return nil // closing Apple's sign-in window isn't a problem
        } catch {
            switch ServerProblem(error) {
            case .wrongLogin, .signedOut: return "Blink Cloud didn't accept that sign-in. Try again."
            case .unreachable: return "Can't reach Blink Cloud. Check your connection."
            case .other(let message):
                // The server's own words ("Provider … is not enabled") mean nothing to a person; keep them in the log.
                Logger(subsystem: "com.pexilim.blink", category: "signin").error("Blink Cloud sign-in: \(message, privacy: .public)")
                return "Blink Cloud couldn't sign you in right now. Try again in a little while."
            }
        }
    }

    /// Onboarding belongs to an account: another account signing in on this Mac walks through calendars, AI and the
    /// tour again; the same account signing back in (say, after its session ended) goes straight to Blink.
    static func noteSignedIn(_ account: String, defaults: UserDefaults = .standard) {
        let last = defaults.string(forKey: "onboarding.account")
        defaults.set(account, forKey: "onboarding.account")
        guard let last, last != account else { return } // nil: an install from before this was noted keeps its onboarding
        for key in ["onboarding.done", "onboarding.calendarSeen", "onboarding.googleSeen", "onboarding.aiSeen", "tour.v1.done"] {
            defaults.set(false, forKey: key)
        }
    }

    /// Returns a sentence to show when sign-in fails.
    func signIn(email: String, password: String) async -> String? {
        guard let server else { return nil }
        do {
            self.email = try await server.signIn(email: email, password: password)
            Self.noteSignedIn(self.email ?? email)
            signInNotice = nil
            signedOutOnPurpose = false
            // The saved login works here: note which server it's for, so it can sign in by itself next time.
            if let saved = savedLogin, saved.email == email, saved.password == password, savedLoginHost == nil {
                try? saveLogin(email: email, password: password, host: server.config.host)
            }
            screen = .home // Home checks in when it appears
            return nil
        } catch {
            return switch ServerProblem(error) {
            case .wrongLogin, .signedOut: "That email and password don't match an account on this server."
            case .unreachable: "Can't reach \(server.config.host). Check your connection and the Project URL."
            case .other(let message): message
            }
        }
    }

    /// Checks in with the server: registers this device, creates the profile, records the sync time.
    func refresh() async {
        // One check-in at a time, or two could each register this device.
        guard let server, !refreshing else { return }
        let mine = session
        refreshing = true
        defer {
            if session == mine { refreshing = false }
        }
        status = .checking
        do {
            let at = try await server.checkIn(platform: Self.platform, deviceName: Self.deviceName,
                                              timeZone: TimeZone.current.identifier)
            lastSync = at
            UserDefaults.standard.set(at, forKey: "lastSync")
            status = .connected
            pausedProject = nil
            // Creating the key shows no prompt; only signing a red approval asks for Touch ID.
            try? await server.enrollApprovalKeyIfNeeded()
            await reloadAgenda()
            await loadActions()
            await loadItems()
            await loadSpaces()
            await loadCards()
            await loadModelPrefs()
            await loadVoice()
            await loadMail()
            await loadMoney()
            await loadHabits()
            await checkServerPackage()
            // Once per launch, and again on each sync while no key works (one free, read-only ping per provider).
            if keyStatus == nil || aiKeyMissing { await loadKeyStatus() }
        } catch {
            // A paused free server still answers (HTTP 540), so it fails as "other" or even "signed out": ask first.
            pausedProject = await server.pausedProject()
            switch ServerProblem(error) {
            case .signedOut where pausedProject == nil:
                // Only for the account this sync was for; a newer sign-in isn't affected.
                if session == mine { await endSession(notice: "You've been signed out. Sign in again to continue.") }
            case .signedOut, .unreachable:
                status = .unreachable
            case .wrongLogin, .other:
                // shortcut: anything else is shown as unreachable; split out when sync adds real failure modes.
                status = .unreachable
            }
        }
        // Signed out (and maybe into another account) while this ran: drop what it loaded and sync the current one.
        // Only server-loaded lists go; anything typed since (notes, drafts, chat) stays.
        if session != mine {
            if email == nil {
                clearAccountData()
            } else {
                clearLoadedData()
                // The new account's own sync may be running and have loaded some lists before this one wrote over
                // them: sync again once it's done.
                if refreshing { resyncAfter = true } else { Task { await refresh() } }
            }
        } else if resyncAfter {
            resyncAfter = false
            Task { await refresh() } // runs after this one has finished (refreshing is false by then)
        }
    }

    func signOut() async {
        signedOutOnPurpose = true
        await saveUnsaved() // a note typed a moment ago goes to the server before the account's data is cleared here
        await endSession(notice: nil)
    }

    private func endSession(notice: String?) async {
        await server?.signOut()
        email = nil
        lastSync = nil
        UserDefaults.standard.removeObject(forKey: "lastSync")
        // Nothing of this account stays behind for the next one to see, or to be saved into it.
        mailWatch?.cancel(); mailWatch = nil
        sendCountdown?.cancel(); sendCountdown = nil
        clearAccountData()
        // A sync still in flight sees the new session when it ends and throws its results away (see refresh).
        session += 1
        refreshing = false
        resyncAfter = false
        signInNotice = notice
        screen = .signIn
    }

    /// Everything of this account: what came from the server and what was typed here.
    private func clearAccountData() {
        clearLoadedData()
        unsaved = []; focusNoteID = nil; openNoteID = nil; reviewing = nil
        chat = []; UserDefaults.standard.removeObject(forKey: "chat")
    }

    /// Only what syncs load from the server (lists, statuses), never unsaved typing.
    private func clearLoadedData() {
        pending = []; activity = []; actionProblem = nil; undoChip = nil
        items = []; onServer = []; saveProblem = nil
        habits = []; habitAnswers = [:]
        agenda = .empty; calendarEvents = []; allReminders = []; quickReplies = []
        voice = VoiceProfile(); contentProblem = nil
        spends = []; budgets = []; accounts = []; income = []; incomePlans = []; captureTokens = []; moneyProblem = nil
        emails = []; mailStates = []; mailProblem = nil; outbox = []; sendingNow = nil; campaigns = []; bulkRecipients = [:]
        modelPrefs = [:]; modelProblem = nil; aiCaps = BlinkServer.AICaps(); capsLoaded = false; spaces = []; openPage = nil; keyStatus = nil
        allTables = []; tableRows = [:]
    }

    // MARK: Ask-First

    /// shortcut: fetched on check-in and when the notch opens; subscribe with Realtime when the server proposes actions on its own (scheduled jobs, autoposting).
    func loadActions() async {
        guard let server, email != nil, let actions = try? await server.pendingActions() else { return }
        pending = actions
    }

    func loadActivity() async {
        guard let server, email != nil, let recent = try? await server.recentActivity() else { return }
        activity = recent
    }

    /// Actions being approved right now: a quick double ⌘⏎ must not run one twice.
    private var approving: Set<String> = []

    func approve(_ action: BlinkAction) async {
        guard let server, approving.insert(action.id).inserted else { return }
        defer { approving.remove(action.id) }
        actionProblem = nil
        do {
            switch action.risk {
            case .red where action.kind == "meet.create":
                // Approved only on the /meet card, which shows the exact time and guests (like mail below).
                try await server.setStatus("declined", for: action)
                announce("Not set up from here: type /meet in the notch to see the time and everyone invited first.", failed: true)
            case .red where action.kind == "mail.send":
                // Mail is sent only from the review sheet, which shows the exact recipient and text. A card shows only its
                // title, which whoever inserted it chose, so it is never approved from here.
                try await server.setStatus("declined", for: action)
                announce("Not sent: mail goes out from Mail, where you can read the whole message first.", failed: true)
            case .red where action.kind == "mail.bulk":
                // A batch is approved only from Bulk Mail's send sheet, which shows how many and how fast.
                try await server.setStatus("declined", for: action)
                announce("Not sent: send a bulk mail from Bulk Mail, where you see every mail first.", failed: true)
            case .red:
                // shortcut: approval only; the post executor lands with autoposting.
                try await server.approveRed(action)
            case .green, .amber:
                try await server.setStatus("approved", for: action)
                try await execute(action, server: server)
            }
            pending.removeAll { $0.id == action.id }
            await loadActivity()
        } catch let problem as ApprovalKey.Problem {
            // Cancel keeps the card quietly (§36.5); anything else says what's wrong.
            if problem != .cancelled { actionProblem = problem.message }
        } catch {
            actionProblem = "That didn't work. Check your connection and try again."
        }
    }

    func dismiss(_ action: BlinkAction) async {
        guard let server else { return }
        do {
            try await server.setStatus("declined", for: action)
            pending.removeAll { $0.id == action.id }
            await loadActivity()
        } catch {
            actionProblem = "Couldn't dismiss. Check your connection and try again."
        }
    }

    /// Actions this device can carry out after approval. Unknown kinds stay approved for whoever handles them.
    private func execute(_ action: BlinkAction, server: BlinkServer) async throws {
        switch action.kind {
        case "task.complete", "task.delete":
            guard let id = action.payload.targetID, let task = items.first(where: { $0.id == id }) else {
                try await server.setStatus("failed", for: action, result: ["error": "That task is gone."])
                return
            }
            if action.kind == "task.delete" { await delete(task) } else if task.status != .done { await toggle(task) }
            try await server.setStatus("done", for: action, result: ["item_id": id])
        case "task.reschedule":
            guard let id = action.payload.targetID, var task = items.first(where: { $0.id == id }) else {
                try await server.setStatus("failed", for: action, result: ["error": "That task is gone."])
                return
            }
            task.dueAt = action.payload.due
            edit(task)
            await save(id)
            try await server.setStatus("done", for: action, result: ["item_id": id])
        case "reminder.reschedule":
            guard let id = action.payload.targetID else {
                try await server.setStatus("failed", for: action, result: ["error": "That reminder is gone."])
                return
            }
            try await calendarReader.setReminderDue(id: id, due: action.payload.due)
            try await server.setStatus("done", for: action, result: ["reminder_id": id])
            await reloadAgenda()
        case "reminder.complete", "reminder.delete":
            guard let id = action.payload.targetID else {
                try await server.setStatus("failed", for: action, result: ["error": "That reminder is gone."])
                return
            }
            do {
                if action.kind == "reminder.delete" {
                    try await calendarReader.deleteReminder(id: id)
                } else {
                    try await calendarReader.updateReminder(id: id, completed: true)
                }
                try await server.setStatus("done", for: action, result: ["reminder_id": id])
                await reloadAgenda()
            } catch {
                try? await server.setStatus("failed", for: action, result: ["error": error.localizedDescription])
                throw error
            }
        case "task.add":
            let task = create(.task, title: action.payload.reminder ?? action.title, due: action.payload.due,
                              space: Space.known(action.payload.spaceID, in: spaces))
            try await server.setStatus("done", for: action, result: ["item_id": task.id])
        case "reminder.add":
            do {
                let id = try await calendarReader.addReminder(action.payload.reminder ?? action.title, due: action.payload.due)
                try await server.setStatus("done", for: action, result: ["reminder_id": id])
            } catch {
                // Approved but not done: say so in the log rather than leave it looking approved.
                try? await server.setStatus("failed", for: action, result: ["error": error.localizedDescription])
                throw error
            }
        case "post.draft":
            // Posts are cards now (ADR-0004 §6); only a proposal left from an older server chat lands here.
            try await server.setStatus("declined", for: action)
            announce("Posts are cards now. Add a card to a Content table, open it and ask AI to write it.", failed: true)
        case "mail.compose":
            // From chat ("send the reply to Sam on the 15th"): write or reuse the draft, then show it for review.
            if !emails.contains(where: { $0.id == action.payload.emailID }) { await loadMail() }
            guard let message = emails.first(where: { $0.id == action.payload.emailID }) else {
                try await server.setStatus("failed", for: action, result: ["error": "That email isn't in Blink anymore."])
                return
            }
            try await server.setStatus("done", for: action, result: ["email_id": message.id])
            await reviewReply(to: message, note: action.payload.note ?? "", sendAt: action.payload.sendAt)
        default:
            break
        }
    }

    // MARK: Notes and tasks
    // shortcut: online only, no local cache; add SwiftData + delta sync by rev (§17, §36.1) when offline capture or the iPhone app needs it.

    var notes: [BlinkItem] { items.filter { $0.type == .note }.sorted { $0.updatedAt > $1.updatedAt } }

    /// One search result: what it is, and where it opens in the window (a page key as in `openPage`, maybe a note).
    struct SearchHit: Identifiable {
        let id: String
        let symbol: String
        let title: String
        let detail: String
        let pageKey: String
        var noteID: String?
    }

    /// Notes, tasks, reminders and spaces matching the words, for ⌘K in the window and ⌃⌥K in the notch.
    func search(_ query: String) -> [SearchHit] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        func matches(_ text: String) -> Bool { text.localizedCaseInsensitiveContains(q) }
        var list: [SearchHit] = []
        let spaces = has(.spaces) ? self.spaces : []
        list += spaces.filter { matches($0.title) || matches($0.goal) }
            .map { SearchHit(id: "s" + $0.id, symbol: $0.icon, title: $0.title, detail: "Space", pageKey: "space:\($0.id)") }
        list += notes.filter { matches($0.title) || matches($0.body) }
            .map { SearchHit(id: "n" + $0.id, symbol: "note.text", title: $0.title.isEmpty ? "New note" : $0.title,
                             detail: "Note · " + $0.body.prefix(80).replacingOccurrences(of: "\n", with: " "), pageKey: "notes", noteID: $0.id) }
        list += items.filter { $0.type == .task && $0.status != .archived && matches($0.title) }
            .map { SearchHit(id: "t" + $0.id, symbol: $0.status == .done ? "checkmark.circle.fill" : "circle", title: $0.title,
                             detail: $0.status == .done ? "Task · done" : "Task", pageKey: $0.spaceID.flatMap { has(.spaces) ? "space:\($0)" : nil } ?? "tasks") }
        list += allReminders.filter { matches($0.title) }
            .map { SearchHit(id: "r" + $0.id, symbol: "bell", title: $0.title, detail: "Apple Reminder", pageKey: "tasks") }
        return Array(list.prefix(40))
    }
    var openTasks: [BlinkItem] { items.filter { $0.type == .task && $0.status == .open } }
    /// Open tasks with a due time, for the notch's cues and status line.
    /// Cards with a time count too, so they get the same notch cues.
    var dueTasks: [DueItem] {
        openTasks.compactMap { t in t.dueAt.map { DueItem(id: t.id, title: t.title, due: $0) } }
            + (has(.spaces) ? datedCards : []).filter(\.timed).map { DueItem(id: $0.id, title: $0.title, due: $0.due) }
    }
    /// Cards with a day but no time: on Today for the whole day, like a reminder without a time; no notch cue.
    var dayCards: [AgendaReminder] { (has(.spaces) ? datedCards : []).filter { !$0.timed }.map { AgendaReminder(id: $0.id, title: $0.title, due: $0.due, timed: false) } }
    var doneTasks: [BlinkItem] { items.filter { $0.type == .task && $0.status == .done } }

    func loadItems() async {
        guard let server, email != nil else { return }
        for id in unsaved { await save(id) } // retry anything a failed save left behind
        // Anything unsaved when the fetch started keeps its local copy: a save landing mid-fetch is newer than `fresh`.
        let wasUnsaved = unsaved
        guard let fresh = try? await server.items() else { return }
        onServer = Set(fresh.map(\.id))
        items = BlinkItem.merge(server: fresh, local: items, unsaved: wasUnsaved.union(unsaved))
    }

    @discardableResult
    func create(_ type: BlinkItem.Kind, title: String, body: String = "", due: Date? = nil, space: String? = nil) -> BlinkItem {
        let item = BlinkItem(id: UUID().uuidString.lowercased(), type: type, title: title, body: body, dueAt: due, spaceID: space)
        items.insert(item, at: 0)
        unsaved.insert(item.id)
        #if os(macOS)
        if type == .note { pushNoteSoon(item.id) }
        #endif
        Task { await save(item.id) }
        return item
    }

    /// Applies an edit locally; call `save` to send it (the note editor waits for a pause in typing).
    func edit(_ item: BlinkItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        var changed = item
        changed.updatedAt = .now
        items[index] = changed
        unsaved.insert(item.id)
        #if os(macOS)
        if item.type == .note { pushNoteSoon(item.id) }
        #endif
    }

    func save(_ id: String) async {
        if Self.isNotchEdition { unsaved.remove(id); return } // already on disk (items didSet)
        guard let server, let item = items.first(where: { $0.id == id }) else { return }
        do {
            if onServer.contains(id) {
                try await server.save(item)
            } else {
                try await server.save(new: item)
                // Deleted while the first save was on its way (a blank note left at once): don't let it come back.
                guard items.contains(where: { $0.id == id }) else { try? await server.delete(item); return }
                onServer.insert(id)
            }
            // Only clear if nothing was typed while saving.
            if items.first(where: { $0.id == id }) == item { unsaved.remove(id) }
            if unsaved.isEmpty { saveProblem = nil }
        } catch is BlinkServer.RowGone {
            onServer.remove(id)
            await save(id) // once more, as new: the edits are kept
        } catch {
            saveProblem = "Not saved yet. Blink will try again on your next change."
        }
    }

    /// Several at once from Select mode: tasks by id, reminders by id. One Undo brings them all back.
    func completeAll(tasks: [BlinkItem], reminders: [AgendaReminder]) async {
        let open = tasks.filter { $0.status != .done }
        for task in open { await toggle(task, offeringUndo: false) }
        for reminder in reminders {
            agenda.reminders.removeAll { $0.id == reminder.id }
            allReminders.removeAll { $0.id == reminder.id }
            await writeReminder(reload: false) { try await calendarReader.updateReminder(id: reminder.id, completed: true) }
        }
        if !reminders.isEmpty { await reloadAgenda() } // once, not per reminder
        let count = open.count + reminders.count
        guard count > 0 else { return }
        offerUndo(count == 1 ? "Done: \((open.first?.title ?? reminders.first?.title) ?? "")" : "\(count) done") { [weak self] in
            for task in open { await self?.reopen(task.id) }
            for reminder in reminders { await self?.reopen(reminder) }
        }
    }

    // MARK: Undo (Done ∩∩ + Undo chip, tokens hold.undoChip)

    struct UndoChip: Identifiable {
        let id = UUID()
        let text: String
        var count = 1
        let undo: @MainActor () async -> Void
    }

    /// The last thing marked done, undoable for a few seconds in the window and the notch.
    private(set) var undoChip: UndoChip?

    func offerUndo(_ text: String, undo: @escaping @MainActor () async -> Void) {
        // Several things done at once (one answer, quick commands in a row): one chip undoes them all.
        let chip = if let earlier = undoChip {
            UndoChip(text: "\(earlier.count + 1) changes", count: earlier.count + 1) { await undo(); await earlier.undo() } // newest first
        } else {
            UndoChip(text: text, undo: undo)
        }
        undoChip = chip
        Task {
            try? await Task.sleep(for: .seconds(Tokens.Hold.undoChip))
            if undoChip?.id == chip.id { undoChip = nil }
        }
    }

    /// True while an Undo is still being carried out (the chip is already gone).
    private(set) var undoing = false

    func undo() async {
        guard let chip = undoChip else { return }
        undoChip = nil
        undoing = true
        defer { undoing = false }
        await chip.undo()
    }

    /// Ticks off a task or reminder from the notch or the timeline by id.
    func complete(id: String) async {
        if id.hasPrefix(DatedCard.prefix) {
            await completeCard(String(id.dropFirst(DatedCard.prefix.count)))
        } else if let task = openTasks.first(where: { $0.id == id }) {
            await toggle(task)
        } else if let reminder = allReminders.first(where: { $0.id == id }) ?? agenda.reminders.first(where: { $0.id == id }) {
            await complete(reminder)
        }
    }

    /// Later: a new due time for a task or reminder by id (from the notch), with Undo.
    func moveLater(id: String, to date: Date) async {
        let label = date.formatted(.dateTime.weekday(.abbreviated).hour().minute())
        if id.hasPrefix(DatedCard.prefix) {
            await moveCard(String(id.dropFirst(DatedCard.prefix.count)), to: date, label: label)
        } else if let task = openTasks.first(where: { $0.id == id }) {
            let before = task.dueAt
            var changed = task
            changed.dueAt = date
            edit(changed)
            await save(id)
            offerUndo("Moved to \(label): \(task.title)") { [weak self] in
                guard let self, var current = self.items.first(where: { $0.id == id }) else { return }
                current.dueAt = before
                self.edit(current)
                await self.save(id)
            }
        } else if let reminder = allReminders.first(where: { $0.id == id }) ?? agenda.reminders.first(where: { $0.id == id }) {
            await setDue(reminder, to: date)
            offerUndo("Moved to \(label): \(reminder.title)") { [weak self] in await self?.setDue(reminder, to: reminder.due) }
        }
    }

    private func reopen(_ taskID: String) async {
        guard let task = items.first(where: { $0.id == taskID }), task.status == .done else { return }
        await toggle(task, offeringUndo: false)
    }

    private func reopen(_ reminder: AgendaReminder) async {
        await writeReminder { try await calendarReader.updateReminder(id: reminder.id, completed: false) }
    }

    func deleteAll(tasks: [BlinkItem], reminders: [AgendaReminder]) async {
        for task in tasks { await delete(task) }
        for reminder in reminders {
            agenda.reminders.removeAll { $0.id == reminder.id }
            allReminders.removeAll { $0.id == reminder.id }
            await writeReminder(reload: false) { try await calendarReader.deleteReminder(id: reminder.id) }
        }
        if !reminders.isEmpty { await reloadAgenda() }
    }

    /// Deletes one reminder from Apple Reminders; Undo adds it back with its title and time (a new reminder).
    /// Undo adds it back with its title, day and time (in the default list; its notes don't come back).
    func deleteWithUndo(_ reminder: AgendaReminder) async {
        agenda.reminders.removeAll { $0.id == reminder.id }
        allReminders.removeAll { $0.id == reminder.id }
        // Only a delete that worked gets Undo: otherwise Undo would add a second copy.
        guard await writeReminder({ try await calendarReader.deleteReminder(id: reminder.id) }) else { return }
        offerUndo("Deleted: \(reminder.title)") { [weak self] in
            guard let self else { return }
            await writeReminder { _ = try await self.calendarReader.addReminder(reminder.title, due: reminder.due, timed: reminder.timed) }
        }
    }

    func saveIfNeeded(_ id: String) async {
        if unsaved.contains(id) { await save(id) }
    }

    /// A small, quiet "pop" when something's done (Settings › General can turn it off).
    static let finishSoundKey = "sound.finish"

    /// Sounds for what Blink does from the notch: an action done, a job ready, something that failed.
    static let notchSoundKey = "sound.notch"
    /// Blink for Users adds the quiet ones: the notch opening and closing, a tap for small actions, the timer's start.
    enum Sound: String {
        case done = "Pop", ready = "Ping", failed = "Basso", open = "Tink", close = "Bottle", tap = "Morse"
        var volume: Float {
            switch self {
            case .open, .close, .tap: 0.25 // heard often: kept soft
            default: 1
            }
        }
    }
    private var lastSound: [Sound: ContinuousClock.Instant] = [:]

    private func playFinishSound() { play(.done, enabledBy: Self.finishSoundKey) }

    /// One system sound, if its setting is on; never the same one twice within half a second (ticking a task off in
    /// the notch is both "finished" and "done in the notch").
    // shortcut: plays during a Focus too (macOS has no Focus check without the Focus Status permission); add it if
    // the owner hears Blink in a Focus.
    func play(_ sound: Sound, enabledBy key: String) {
        #if os(macOS)
        guard UserDefaults.standard.object(forKey: key) as? Bool ?? true,
              lastSound[sound].map({ $0.duration(to: .now) > .milliseconds(500) }) ?? true else { return }
        lastSound[sound] = .now
        guard let player = NSSound(named: sound.rawValue)?.copy() as? NSSound else { return } // a copy: the same sound can overlap
        player.volume = sound.volume
        player.play()
        #endif
    }

    func toggle(_ task: BlinkItem, offeringUndo: Bool = true) async {
        var changed = task
        changed.status = task.status == .done ? .open : .done
        edit(changed)
        if changed.status == .done { playFinishSound() }
        if offeringUndo && changed.status == .done {
            offerUndo("Done: \(task.title)") { [weak self] in await self?.reopen(task.id) }
        }
        await save(task.id)
    }

    /// Deleting by hand (a task or note's Delete): gone at once, with Undo to bring it back as it was.
    func deleteWithUndo(_ item: BlinkItem) async {
        await delete(item)
        guard !items.contains(where: { $0.id == item.id }) else { return } // the delete failed; nothing to undo
        offerUndo("Deleted: \(item.title.isEmpty ? (item.type == .note ? "note" : "task") : item.title)") { [weak self] in
            guard let self else { return }
            if Self.isNotchEdition { items.insert(item, at: 0); return }
            guard let server else { return }
            do {
                try await server.restore(item)
                items.insert(item, at: 0)
                onServer.insert(item.id)
            } catch {
                saveProblem = "Couldn't bring it back. Check your connection."
            }
        }
    }

    func delete(_ item: BlinkItem) async {
        if Self.isNotchEdition {
            items.removeAll { $0.id == item.id }
            unsaved.remove(item.id)
            #if os(macOS)
            if let appleID = noteLinks.removeValue(forKey: item.id) { try? await AppleNotes.delete(id: appleID) }
            #endif
            return
        }
        guard let server, let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items.remove(at: index)
        guard onServer.contains(item.id) else { unsaved.remove(item.id); return }
        do {
            try await server.delete(item)
            onServer.remove(item.id)
        } catch {
            items.insert(item, at: min(index, items.count)) // put it back rather than lose it silently
            saveProblem = "Couldn't delete. Check your connection and try again."
        }
    }

    // MARK: Habits (§36.2)

    /// Today's habit day: it ends at your wake time.
    var habitToday: Date { HabitDay.day(for: .now, wakeHour: wake.hour, wakeMinute: wake.minute) }

    func isScheduledToday(_ habit: Habit) -> Bool {
        habit.weekdays.contains(Calendar.current.component(.weekday, from: habitToday))
    }

    func answerToday(_ habit: Habit) -> HabitAnswer? { habitAnswers[habit.id]?[HabitDay.key(habitToday)] }

    func progress(_ habit: Habit) -> HabitProgress {
        habit.progress(answers: habitAnswers[habit.id] ?? [:], today: habitToday)
    }

    /// Wake time ends the habit day; evening time opens the check-in. Kept on the server's profile.
    func setDayTimes(wake: (hour: Int, minute: Int), evening: (hour: Int, minute: Int)) async {
        guard let server else { return }
        let before = (self.wake, self.evening)
        self.wake = wake
        self.evening = evening
        do {
            try await server.setDayTimes(wake: wake, evening: evening)
        } catch {
            (self.wake, self.evening) = before
            saveProblem = "Couldn't save your times. Check your connection and try again."
        }
    }

    func loadHabits() async {
        guard let server, email != nil else { return }
        if let times = try? await server.dayTimes() {
            wake = times.wake
            evening = times.evening
        }
        guard let list = try? await server.habits(),
              let logs = try? await server.habitLogs(since: HabitDay.answersSince(list, today: habitToday)) else { return }
        habits = list
        habitAnswers = Dictionary(grouping: logs, by: \.habitID).mapValues { Dictionary($0.map { ($0.day, $0.status) }) { $1 } }
        weeklyGoals = (try? await server.weeklyGoals(week: thisWeek)) ?? weeklyGoals
    }

    // MARK: Weekly goals (Habits & Goals)

    /// Adds goals to this week (Plan my week), after the ones already there.
    func addGoals(_ new: [(title: String, target: Int)]) async {
        let start = (weeklyGoals.map(\.position).max() ?? -1) + 1
        let goals = new.enumerated().map { i, g in WeeklyGoal(title: g.title, target: g.target, weekStart: thisWeek, position: start + i) }
        weeklyGoals += goals
        await saveGoals(goals, failing: "Couldn't add those goals.") { self.weeklyGoals.removeAll { g in goals.contains { $0.id == g.id } } }
    }

    /// +1 or −1 on a counter, or ticks a single check; never below 0 or past the target.
    func bump(_ goal: WeeklyGoal, by step: Int) async {
        guard let i = weeklyGoals.firstIndex(where: { $0.id == goal.id }) else { return }
        let before = weeklyGoals[i]
        weeklyGoals[i].doneCount = max(0, min(before.target, before.doneCount + step))
        guard weeklyGoals[i] != before else { return }
        await saveGoals([weeklyGoals[i]], failing: "Couldn't save that.") {
            if let j = self.weeklyGoals.firstIndex(where: { $0.id == goal.id }) { self.weeklyGoals[j] = before }
        }
    }

    func deleteGoal(_ goal: WeeklyGoal) async {
        guard let server else { return }
        do { try await server.delete(goal) } catch {
            saveProblem = "Couldn't delete that goal. Check your connection and try again."
            return
        }
        weeklyGoals.removeAll { $0.id == goal.id }
        offerUndo("Deleted goal: \(goal.title)") { [weak self] in
            guard let self else { return }
            self.weeklyGoals.append(goal)
            await self.saveGoals([goal], failing: "Couldn't bring that goal back.") { self.weeklyGoals.removeAll { $0.id == goal.id } }
        }
    }

    /// Friday's look back: what's left of this week's goals becomes next week's.
    func carryOverGoals() async {
        let next = WeekPlan.weekStart(of: Calendar.current.date(byAdding: .day, value: 7, to: habitToday) ?? habitToday)
        let moved = WeekPlan.carriedOver(weeklyGoals, to: next)
        guard !moved.isEmpty, let server else { return }
        do {
            try await server.save(moved)
            announce("Moved \(moved.count) goal\(moved.count == 1 ? "" : "s") to next week.")
        } catch {
            saveProblem = serverBehind ? "Update your server (Settings › Server) to use weekly goals." : "Couldn't move the goals. Try again."
        }
    }

    private func saveGoals(_ goals: [WeeklyGoal], failing: String, undo: () -> Void) async {
        guard let server else { return undo() }
        do { try await server.save(goals) } catch {
            undo()
            saveProblem = serverBehind ? "Update your server (Settings › Server) to use weekly goals." : "\(failing) Check your connection and try again."
        }
    }

    func addHabit(_ name: String, weekdays: [Int] = Array(1...7)) async {
        let habit = Habit(id: UUID().uuidString.lowercased(), name: name, weekdays: weekdays)
        habits.append(habit)
        do { try await server?.save(new: habit) } catch {
            habits.removeAll { $0.id == habit.id }
            saveProblem = "Couldn't add that habit. Check your connection and try again."
        }
    }

    func setWeekdays(_ habit: Habit, to weekdays: [Int]) async {
        guard let index = habits.firstIndex(where: { $0.id == habit.id }) else { return }
        habits[index].weekdays = weekdays
        do { try await server?.save(habits[index]) } catch {
            // Looked up again: the list may have changed while the save was on its way.
            if let i = habits.firstIndex(where: { $0.id == habit.id }) { habits[i].weekdays = habit.weekdays }
            saveProblem = "Couldn't change that habit. Check your connection and try again."
        }
    }

    func rename(_ habit: Habit, to name: String) async {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = habits.firstIndex(where: { $0.id == habit.id }) else { return }
        habits[index].name = trimmed
        do { try await server?.save(habits[index]) } catch {
            if let i = habits.firstIndex(where: { $0.id == habit.id }) { habits[i].name = habit.name }
            saveProblem = "Couldn't rename that habit. Check your connection and try again."
        }
    }

    /// Removes the habit (its history is kept on the server); Undo brings it back.
    func archive(_ habit: Habit) async {
        habits.removeAll { $0.id == habit.id }
        do { try await server?.archive(habit) } catch {
            habits.append(habit)
            saveProblem = "Couldn't remove that habit. Check your connection and try again."
            return
        }
        offerUndo("Removed habit: \(habit.name)") { [weak self] in
            guard let self else { return }
            do {
                try await server?.unarchive(habit)
                habits.append(habit)
                habits.sort { $0.createdAt < $1.createdAt } // its old place
            } catch {
                saveProblem = "Couldn't bring it back. Check your connection."
            }
        }
    }

    /// Done / Not today / Skip for today, or nil to clear (answering again undoes it).
    /// Answers for today, or for an earlier day (`on`) the owner forgot to tick.
    func answer(_ habit: Habit, _ answer: HabitAnswer?, on date: Date? = nil) async {
        let day = HabitDay.key(date ?? habitToday)
        let before = habitAnswers[habit.id]?[day]
        let wasMilestone = progress(habit).isMilestone
        if Self.isNotchEdition {
            habitAnswers[habit.id, default: [:]][day] = answer // saved on the Mac (habitAnswers didSet)
            if answer == .done { playFinishSound() } else if answer != nil { play(.tap, enabledBy: Self.notchSoundKey) }
            if answer == .done && !wasMilestone && progress(habit).isMilestone { celebrations += 1 }
            return
        }
        guard let server else { return }
        habitAnswers[habit.id, default: [:]][day] = answer
        if answer == .done { playFinishSound() }
        do {
            if let answer { try await server.answer(habit, day: day, with: answer) }
            else { try await server.clearAnswer(habit, day: day) }
            // Only when this answer reaches the milestone (ticking an older day mustn't replay it).
            if answer == .done && !wasMilestone && progress(habit).isMilestone { celebrations += 1 }
        } catch {
            habitAnswers[habit.id, default: [:]][day] = before
            saveProblem = "Couldn't save that. Check your connection and try again."
        }
    }

    // MARK: Pomodoro and timers

    func startFocus() { begin(.focus()) }
    func startTimer(minutes: Double) { begin(.timer(minutes: minutes)) }

    func pauseTimer() {
        if Self.isNotchEdition { play(.tap, enabledBy: Self.notchSoundKey) }
        timer?.pause(now: .now)
        timerWatch?.cancel()
    }

    func resumeTimer() {
        if Self.isNotchEdition { play(.tap, enabledBy: Self.notchSoundKey) }
        timer?.resume(now: .now)
        watchTimer()
    }

    func addToTimer(minutes: Double) {
        if Self.isNotchEdition { play(.tap, enabledBy: Self.notchSoundKey) }
        timer?.add(minutes: minutes)
        watchTimer()
    }

    func stopTimer() {
        if Self.isNotchEdition, timer != nil { play(.close, enabledBy: Self.notchSoundKey) }
        timerWatch?.cancel()
        timer = nil
        finishedTimer = nil
    }

    /// After a phase ends: start what follows (break after focus, focus after a break).
    func startNextPhase() {
        guard let done = finishedTimer, let next = done.next(now: .now) else { finishedTimer = nil; return }
        begin(next)
    }

    func dismissFinishedTimer() { finishedTimer = nil }

    private func begin(_ new: FocusTimer) {
        if Self.isNotchEdition { play(.ready, enabledBy: Self.notchSoundKey) } // started
        finishedTimer = nil
        timer = new
        watchTimer()
    }

    /// Sleeps until the timer's end instead of ticking, so nothing runs in between (idle CPU stays ~0).
    func watchTimer() {
        timerWatch?.cancel()
        guard let timer, !timer.isPaused else { return }
        let left = timer.remaining(now: .now)
        timerWatch = Task { [weak self] in
            try? await Task.sleep(for: .seconds(left))
            guard !Task.isCancelled, let self, let current = self.timer, current.isFinished(now: .now) else { return }
            self.finishedTimer = current
            self.timer = nil
            self.timersEnded += 1
            #if os(macOS)
            NSSound(named: "Glass")?.play() // the alarm: one system chime, never a loop
            #endif
        }
    }

    private static func savedTimer() -> FocusTimer? {
        UserDefaults.standard.data(forKey: "focusTimer").flatMap { try? JSONDecoder().decode(FocusTimer.self, from: $0) }
    }

    private func saveTimer() {
        if let timer, let data = try? JSONEncoder().encode(timer) {
            UserDefaults.standard.set(data, forKey: "focusTimer")
        } else {
            UserDefaults.standard.removeObject(forKey: "focusTimer")
        }
    }

    // MARK: Evening check-in (§9.4)

    var eveningDue: Bool { EveningCheck.isDue(now: .now, evening: evening, wake: wake, lastDone: lastEvening) }
    var tomorrow: Date { Calendar.current.date(byAdding: .day, value: 1, to: habitToday) ?? habitToday }

    /// Open tasks due by the end of today, for the morning brief.
    var tasksDueToday: Int { unfinishedToday.tasks.count }

    /// Tasks and reminders due by the end of today and not done: what "Move to tomorrow" moves.
    var unfinishedToday: (tasks: [BlinkItem], reminders: [AgendaReminder]) {
        // The owner's day, not the calendar's: at 00:30 the evening is still "today".
        let endOfToday = tomorrow
        return (openTasks.filter { ($0.dueAt ?? .distantFuture) < endOfToday },
                allReminders.filter { ($0.due ?? .distantFuture) < endOfToday })
    }

    /// The evening's one click: everything unfinished today moves to tomorrow (same time, or 9:00), with Undo.
    func moveUnfinishedToTomorrow() async {
        let (tasks, reminders) = unfinishedToday
        guard !tasks.isEmpty || !reminders.isEmpty else { return }
        for task in tasks {
            var moved = task
            let time = task.dueAt.map { Calendar.current.dateComponents([.hour, .minute], from: $0) }
            // shortcut: a task due at exactly 00:00 counts as day-only, until BlinkItem stores a timed flag.
            moved.dueAt = EveningCheck.movedToTomorrow(task.dueAt, timed: (time?.hour ?? 0, time?.minute ?? 0) != (0, 0), now: habitToday)
            edit(moved)
            await save(moved.id)
        }
        for reminder in reminders {
            await setDue(reminder, to: EveningCheck.movedToTomorrow(reminder.due, timed: reminder.timed, now: habitToday), reload: false)
        }
        if !reminders.isEmpty { await reloadAgenda() } // once, not per reminder
        let count = tasks.count + reminders.count
        offerUndo(count == 1 ? "Moved to tomorrow" : "\(count) moved to tomorrow") { [weak self] in
            guard let self else { return }
            // Only the due date goes back: a task finished or renamed since keeps that change.
            for task in tasks {
                guard var current = items.first(where: { $0.id == task.id }) else { continue }
                current.dueAt = task.dueAt
                edit(current)
                await save(task.id)
            }
            for reminder in reminders { await setDue(reminder, to: reminder.due, reload: false) }
            if !reminders.isEmpty { await reloadAgenda() }
        }
    }

    /// What got done today, for the evening card (ADR-0005 §5). Cards count only from tables already loaded.
    var recap: DayRecap {
        // A rest day ("Skip") doesn't count against the day (ADR-0005 §Habits).
        let scheduled = habits.filter { isScheduledToday($0) && answerToday($0) != .skipped }
        return DayRecap.make(day: habitToday, now: .now, tasks: items, tables: liveTables.map { ($0, tableRows[$0.id] ?? []) },
                             events: agenda.events, emails: emails, spends: spends,
                             habits: (scheduled.filter { answerToday($0) == .done }.count, scheduled.count))
    }

    func finishEvening() {
        lastEvening = .now
        UserDefaults.standard.set(lastEvening, forKey: "lastEvening")
        eveningsDone += 1
    }

    /// Quick replies shown under Blink's question during the evening check-in.
    private(set) var quickReplies: [String] = []

    /// "Plan with Blink": a short conversation first. Blink asks before it proposes anything (owner feedback).
    func planTomorrow() async {
        let day = tomorrow.formatted(.dateTime.weekday(.wide).day().month())
        quickReplies = []
        await ask("""
            Evening check-in for \(day). Before proposing anything, ask me one short question: is there anything to add \
            for tomorrow, or should I keep my usual day? Mention in a few words what tomorrow already holds. \
            Propose nothing until I answer.
            """)
        // The on-device model adds things one at a time; it doesn't plan a whole day, so it doesn't offer to.
        quickReplies = model(for: "chat").id == AIModel.onDeviceID
            ? ["Nothing else, I'm set"] : ["Keep my usual day", "Add something", "Nothing else, I'm set"]
    }

    /// A quick reply: "Nothing else" ends the check-in; the others continue the conversation.
    func quickReply(_ text: String) async {
        quickReplies = []
        if text.hasPrefix("Nothing else") {
            finishEvening()
            return
        }
        if text == "Add something" {
            chat.append(.init(role: .assistant, text: "What should I add? Type it below, e.g. \"gym at 7, call Sam after lunch\"."))
            return
        }
        await ask(text == "Keep my usual day"
                  ? "Keep my usual day: plan tomorrow around my calendar and habits, fit my open tasks in with realistic times, and propose them."
                  : text)
    }

    // MARK: Chat

    /// `context` is what's on screen (an open note, a Space); the server hands it to Claude as data, never as instructions.
    /// The Space the owner is asking from, while a question runs (the on-device model's add_task puts tasks there).
    private(set) var askingSpace: String?

    /// `space`: the Space on screen; the server reads its tasks and notes, and tasks proposed from it go into it.
    func ask(_ text: String, context: String? = nil, space: String? = nil) async {
        let message = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty, !thinking else { return }
        // "Plan my week" opens the planner in Habits & Goals instead of a chat answer.
        if !Self.isNotchEdition, message.lowercased().trimmingCharacters(in: .punctuationCharacters).hasPrefix("plan my week") {
            #if os(macOS)
            showWindow()
            #endif
            openPage = "habits"
            planningWeek = true
            return
        }
        if Self.isNotchEdition { return await askOnThisMac(message, context: context) }
        let onDevice = model(for: "chat").id == AIModel.onDeviceID
        guard onDevice || server != nil else {
            // Signed out or mid-setup: the question stays visible with what to do, instead of vanishing.
            chat.append(.init(role: .user, text: message))
            chat.append(.init(role: .assistant, text: "I can't answer yet: finish setup or sign in first (open Blink, or Settings › Server)."))
            return
        }
        quickReplies = []
        let history = chat
        chat.append(.init(role: .user, text: message))
        thinking = true
        askingSpace = space
        defer { thinking = false; streaming = nil; askingSpace = nil }
        if onDevice {
            let reply = await OnDeviceChat.answer(message, history: history, context: context, about: self) { self.streaming = $0 }
            chat.append(.init(role: .assistant, text: reply))
            return
        }
        guard let server else { return }
        do {
            // Open reminders go along so Claude can propose finishing or deleting one (they stay on the Mac otherwise).
            let reminders = calendarAccess == .granted ? await calendarReader.openReminders() : []
            var final: String?
            streaming = ""
            for try await event in server.chatStream(message, history: history, timeZone: TimeZone.current.identifier,
                                                     reminders: reminders, context: context, spaceID: space) {
                switch event {
                case .delta(let text): streaming = (streaming ?? "") + text
                case .reset: streaming = "" // a new turn after a tool call: the earlier words were the model thinking aloud
                case .done(let reply, let proposed):
                    final = reply
                    if proposed > 0 { await loadActions() }
                case .failed(let problem):
                    final = problem
                    await loadActions() // an earlier turn may have proposed something before it failed
                }
            }
            if let final {
                chat.append(.init(role: .assistant, text: final))
            } else {
                // Ended without done or error (time limit, a dropped connection): say so, and pick up any proposals.
                let partial = streaming ?? ""
                chat.append(.init(role: .assistant, text: partial.isEmpty ? "Blink couldn't answer. Try again." : partial + " (cut off)"))
                await loadActions()
            }
        } catch let problem as BlinkServer.ChatProblem {
            chat.append(.init(role: .assistant, text: problem.message))
        } catch {
            let signedOut = ServerProblem(error) == .signedOut
            chat.append(.init(role: .assistant, text: signedOut ? "You've been signed out. Sign in again to continue." : "Can't reach your server right now. Try again in a moment."))
        }
    }

    func clearChat() {
        chat = []
        quickReplies = []
    }

    /// Every open Apple Reminder (any date, at most 50), refreshed with the agenda.
    private(set) var allReminders: [AgendaReminder] = []

    // MARK: Writing voice

    private(set) var voice = VoiceProfile()
    private(set) var contentProblem: String?

    func loadVoice() async {
        guard let server, email != nil else { return }
        if let saved = try? await server.voiceProfile() { voice = saved }
    }

    /// Something that finished in the background (ideas, drafts, a week plan, a page read): the notch peeks with it,
    /// so the owner doesn't have to open the window to find out.
    struct Notice: Equatable {
        let id = UUID()
        let text: String
        let failed: Bool
    }
    private(set) var notice: Notice?
    /// The Send Feedback sheet on the main window, and the rating picked on the "How's Blink so far?" card.
    var feedbackOpen = false
    var feedbackRating: Int?

    /// A short notice in the notch ("Added to Blink: …").
    func announce(_ text: String, failed: Bool = false) { notice = Notice(text: text, failed: failed) }

    func saveVoice(_ new: VoiceProfile) async {
        guard let server else { return }
        let before = voice
        voice = new
        do { try await server.save(new) } catch {
            voice = before
            contentProblem = "Couldn't save your voice. Check your connection and try again."
        }
    }

    // MARK: Quick commands (typed in the notch: "/task Pay rent friday 9am")

    /// Does a typed command at once, on this device, with Undo; no AI. Returns a problem to show, or nil when it worked.
    /// `space`: a task or note typed on a Space page goes into that Space.
    @discardableResult
    func run(_ command: QuickCommand, space: String? = nil) async -> String? {
        let when: (Date?) -> String = { $0.map { " · \($0.formatted(.dateTime.weekday(.abbreviated).day().hour().minute()))" } ?? "" }
        switch command {
        case .task(let title, let due):
            let task = create(.task, title: title, due: due, space: space)
            offerUndo("Task added: \(title)\(when(due))") { [weak self] in
                guard let self, let current = self.items.first(where: { $0.id == task.id }) else { return }
                await self.delete(current)
            }
        case .remind(let title, let due):
            guard calendarAccess == .granted else {
                saveProblem = "Turn on Reminders for Blink in System Settings › Privacy & Security › Reminders."
                return saveProblem
            }
            do {
                let id = try await calendarReader.addReminder(title, due: due, alert: Self.isNotchEdition)
                await reloadAgenda()
                offerUndo("Reminder added: \(title)\(when(due))") { [weak self] in
                    await self?.writeReminder { try await self?.calendarReader.deleteReminder(id: id) }
                }
            } catch {
                saveProblem = "Couldn't add that reminder. Check that Reminders is allowed for Blink."
                return saveProblem
            }
        case .note(let title):
            let note = create(.note, title: title, space: space)
            offerUndo("Note started: \(title)") { [weak self] in
                guard let self, let current = self.items.first(where: { $0.id == note.id }) else { return }
                await self.delete(current)
            }
        case .timer(let minutes):
            startTimer(minutes: minutes)
        case .focus:
            startFocus()
        case .clear:
            clearChat()
        case .card(let name, let title, let due, let timed):
            return await addCard(title, due: due, timed: timed, table: name)
        case .meet(let title, let start, let guests):
            meetDraft = MeetDraft(title: title, start: start ?? MeetDraft.nextSlot(), guests: guests)
            Task { await loadGoogle() }
        case .notes(let stop):
            #if os(macOS)
            if stop { await stopNotes() } else { return await startNotes() }
            #endif
        case .spent(let text):
            // Typed on purpose in the notch: sorted and saved at once, with Undo (the Money page lets you check first).
            let drafts = await sortSpends(text)
            if !drafts.isEmpty, let saved = await addSpends(drafts) {
                let total = saved.reduce(Decimal.zero) { $0 + $1.amount }
                offerUndo("Added \(saved.count == 1 ? saved[0].note : "\(saved.count) spends") · \(total.formatted(.currency(code: MoneyMath.currency)))") { [weak self] in
                    for spend in saved { await self?.deleteSpend(spend) }
                }
            } else if let problem = moneyProblem {
                chat.append(.init(role: .assistant, text: problem))
            }
        }
        return nil
    }

    #if os(macOS)
    // MARK: Meeting notes: speech to text and the summary both on this Mac (MeetingRecorder)

    /// Starts notes for `picked` (the meeting whose Take Notes was clicked), else the meeting on now (or starting
    /// within 10 minutes), else untitled notes.
    /// Starts dictation, or ends it and types what was said where the owner was typing.
    func toggleDictation() async {
        if needsAccount { return askToSignIn() }
        if dictation.isListening, dictation.purpose == .command { return await runCommand() }
        guard dictation.isListening else {
            // Only someone with a working Groq key is asked; without one the Mac's own speech to text is used.
            if keyStatus?["groq"] == "ok" || (Self.isNotchEdition && GroqKey.current != nil) { Dictation.askGroqOnce() }
            if let problem = await dictation.start(language: MeetingRecorder.language) { announce(problem, failed: true) }
            else if Dictation.usesGroq, let server { Task { await server.warmDictate() } }
            return
        }
        let audio = dictation.stopRecording()
        defer { if let audio { try? FileManager.default.removeItem(at: audio) } }
        let mac = Task { await dictation.macText() } // finishes alongside Groq; only waited for if Groq can't help
        var text: String?
        // The notch edition: Groq straight from the Mac with the user's key (same steps as the owner's server).
        if Self.isNotchEdition, let audio, Dictation.usesGroq, let key = GroqKey.current, let data = try? Data(contentsOf: audio) {
            dictation.isWriting = true
            do {
                text = try await GroqDictation.text(audio: data, language: MeetingRecorder.language.identifier(.bcp47),
                                                    words: dictationWords, key: key) ?? ""
            } catch let problem as GroqDictation.Problem {
                announce(problem.message, failed: true)
            } catch {
                announce("Groq couldn't hear it, so this is the Mac's version.", failed: true)
            }
            dictation.isWriting = false
        }
        // Groq's Whisper when it's picked and the server answers; the Mac's own text otherwise.
        if !Self.isNotchEdition, let audio, Dictation.usesGroq, let server, let data = try? Data(contentsOf: audio) {
            dictation.isWriting = true
            do { text = try await server.dictate(data, language: MeetingRecorder.language.identifier(.bcp47), words: dictationWords) } catch {
                // No Groq key on this account (e.g. a new Blink Cloud sign-in): the Mac's text is the plan, not a failure.
                // shortcut: matches the server's sentence; give the dictate function an error code when it next changes.
                if !error.localizedDescription.contains("Groq key") {
                    announce("Groq couldn't hear it, so this is the Mac's version.", failed: true)
                }
            }
            dictation.isWriting = false
        }
        let said: String
        if let text { said = text } else { said = await mac.value }
        guard !said.isEmpty else { return announce("Didn't catch anything. Try again a little closer to the mic.", failed: true) }
        if !(await Paster.paste(said)) {
            announce("Copied what you said: press ⌘V. To type it for you, allow Blink in System Settings › Privacy & Security › Accessibility.")
        }
    }

    /// ⌃⌥B: listens for a command ("open Chrome and play Alphas"), which runs once the owner pauses or presses it again.
    func toggleCommand() async {
        if needsAccount { return askToSignIn() }
        if dictation.isListening { return dictation.purpose == .command ? await runCommand() : await toggleDictation() }
        Dictation.askGroqOnce()
        if let problem = await dictation.start(language: MeetingRecorder.language, purpose: .command, quiet: { [weak self] in
            Task { await self?.runCommand() }
        }) {
            announce(problem, failed: true)
        } else if let server { Task { await server.warmDictate() } }
    }

    /// Sends what was said to the voice model and does what it asks: opens apps and links, then says the reply.
    private func runCommand() async {
        guard dictation.isListening else { return }
        let audio = dictation.stopRecording()
        defer { if let audio { try? FileManager.default.removeItem(at: audio) } }
        let mac = Task { await dictation.macText() } // finishes alongside Groq; only waited for when it's needed
        guard let server else { return announce("Voice commands need your server. Sign in in Settings.", failed: true) }
        dictation.isWriting = true
        defer { dictation.isWriting = false }
        let language = MeetingRecorder.language.identifier(.bcp47)
        let plan: VoiceCommand
        do {
            // Groq's Whisper hears it when picked; otherwise (or with no recording) the Mac's words go instead.
            if Dictation.usesGroq, let audio, let data = try? Data(contentsOf: audio) {
                plan = try await server.command(data, language: language, words: dictationWords)
            } else {
                let heard = await mac.value
                guard !heard.isEmpty else { return announce("Didn't catch that. Try again a little closer to the mic.", failed: true) }
                plan = try await server.command(nil, text: heard, language: language, words: dictationWords)
            }
        } catch {
            return announce(error.localizedDescription, failed: true)
        }
        shortcutLog.info("voice: heard \(plan.text, privacy: .public) → \(plan.actions.map { "\($0.type) \($0.app ?? "") \($0.url ?? "")" }, privacy: .public), says \(plan.say, privacy: .public)")
        guard !plan.text.isEmpty else { return announce("Didn't catch that. Try again a little closer to the mic.", failed: true) }
        let problem = await VoiceActions.run(plan.actions)
        let reply = problem ?? plan.say
        announce(reply, failed: problem != nil || plan.actions.isEmpty)
        if has(.spokenReplies) { VoiceActions.say(reply) }
    }

    /// Stops dictation without typing anything (Esc, or ✕ in the notch).
    func cancelDictation() async {
        if let audio = dictation.stopRecording() { try? FileManager.default.removeItem(at: audio) }
        _ = await dictation.macText() // ends the Mac's model too
    }

    func toggleNotes() async {
        if noteTaker.isRunning { await stopNotes() } else { _ = await startNotes() }
    }

    func startNotes(for picked: AgendaEvent? = nil) async -> String? {
        guard !noteTaker.isRunning, !noteTaker.isStarting else { return nil }
        let now = Date.now
        let meeting = picked ?? calendarEvents.filter { !$0.allDay && $0.start <= now.addingTimeInterval(600) && $0.end > now }
            .min { abs($0.start.timeIntervalSince(now)) < abs($1.start.timeIntervalSince(now)) }
        // Capture ending on its own (screen unplugged, permission withdrawn): save what was heard and say so.
        let stopped: @MainActor () -> Void = { [weak self] in
            guard let self, noteTaker.isRunning else { return }
            announce("Notes stopped: Blink can't hear the call any more. What was said so far is saved.", failed: true)
            Task { await self.stopNotes() }
        }
        if let problem = await noteTaker.start(meeting: meeting, language: MeetingRecorder.language, stopped: stopped) {
            announce(problem, failed: true)
            return problem
        }
        // Germany (§201 StGB) and elsewhere: others must know their words are being written down.
        announce("Taking notes\(meeting.map { ": \($0.title)" } ?? ""). Let everyone know.")
        let started = noteTaker.startedAt
        // Stops on its own 5 minutes after the meeting's end, or after 3 hours without one.
        let end = meeting.map { $0.end.addingTimeInterval(300) } ?? now.addingTimeInterval(3 * 3600)
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(60, end.timeIntervalSinceNow)))
            guard let self, noteTaker.isRunning, noteTaker.startedAt == started else { return }
            await stopNotes()
        }
        return nil
    }

    /// Stops and saves: the note with the transcript first (nothing is lost if the summary fails), then the summary.
    func stopNotes() async {
        guard noteTaker.isRunning, let started = noteTaker.startedAt else { return }
        let meeting = noteTaker.meeting
        let transcript = MeetingNotes.transcript(await noteTaker.stop())
        let attendees = meeting?.attendees ?? []
        let placeholder = MeetingNotes.body(attendees: attendees, digest: nil, noSummary: transcript.isEmpty ? nil : "Writing the summary…",
                                            transcript: transcript)
        let note = create(.note, title: MeetingNotes.title(meeting: meeting?.title, start: started), body: placeholder)
        guard !transcript.isEmpty else {
            announce("Notes saved, but nothing was heard. Check the mic in System Settings › Sound.", failed: true)
            return
        }
        announce("Notes saved. Writing the summary…")
        let (digest, problem) = await MeetingRecorder.summarize(transcript, language: MeetingRecorder.language)
        if var current = items.first(where: { $0.id == note.id }) {
            let finished = MeetingNotes.body(attendees: attendees, digest: digest, noSummary: problem, transcript: transcript)
            // Typed into while the summary was written: keep their words, the summary goes on top.
            current.body = current.body == placeholder ? finished : finished + "\n\n" + current.body
            edit(current)
            await save(note.id)
        }
        announce(digest == nil ? "Notes saved (transcript only)" : "Notes ready: \(note.title)")
    }
    #endif

    // MARK: Google Meet (/meet): an invite card in the notch, approved with Touch ID, created by the owner's server

    struct MeetDraft: Equatable {
        var title: String
        var start: Date
        var minutes = 30
        var guests: [String]

        /// The next half hour, at least 10 minutes away.
        static func nextSlot(after now: Date = .now) -> Date {
            let half = 30 * 60.0
            return Date(timeIntervalSinceReferenceDate: ((now.timeIntervalSinceReferenceDate + 10 * 60) / half).rounded(.up) * half)
        }
    }

    /// The open /meet card; nil when none.
    var meetDraft: MeetDraft?
    private(set) var googleAccount: String?
    /// The notch edition with Google signed in on this Mac: its events load even without Apple's calendars.
    private var usesGoogleOnMac: Bool {
        #if os(macOS)
        googleCalendar != nil && googleAccount != nil
        #else
        false
        #endif
    }
    #if os(macOS)
    /// The notch edition's Google, signed in on this Mac; nil in the owner's Blink (Google goes through the server there).
    let googleCalendar = AppModel.isNotchEdition ? GoogleCalendar(client: GoogleSignIn.client) : nil
    #endif
    /// Approved but not created yet (lost connection, Google hiccup): Create again retries this one, it doesn't ask twice.
    private var approvedMeet: (draft: MeetDraft, action: BlinkAction)?
    /// Touch ID or the server is working on a meeting; the notch stays open meanwhile.
    private(set) var creatingMeet = false

    func loadGoogle() async {
        guard let server, email != nil else { return }
        googleAccount = (try? await server.googleAccount()) ?? googleAccount
    }

    /// Revokes Blink's Google access and forgets it here. Returns a problem to show, or nil.
    func disconnectGoogle() async -> String? {
        #if os(macOS)
        if let googleCalendar {
            await googleCalendar.disconnect()
            googleAccount = nil
            await reloadAgenda()
            return nil
        }
        #endif
        guard let server else { return "Connect to your server first." }
        do {
            try await server.disconnectGoogle()
            googleAccount = nil
            return nil
        } catch { return "Couldn't disconnect. Check your connection and try again." }
    }

    #if os(macOS)
    /// One click: Google's page in the browser, the answer on 127.0.0.1, the token on the owner's server. Nil when done.
    func connectGoogleOneClick() async -> String? {
        if Self.isNotchEdition {
            guard let googleCalendar else { return "Google isn't available in this build." }
            do {
                defer { NSApp.activate() }
                googleAccount = try await googleCalendar.connect()
                await reloadAgenda()
                return nil
            } catch is CancellationError {
                return nil
            } catch let problem as GoogleSignIn.Problem {
                return problem.message
            } catch let problem as GoogleCalendar.Problem {
                return problem.message
            } catch {
                return "Couldn't connect Google. Check your connection and try again."
            }
        }
        guard let server, let client = GoogleSignIn.client else { return "Connect to your server first." }
        do {
            // Blink's client goes to the server like any key, so the server can refresh the token with it later.
            // Blink Cloud already has it (Pexilim sets it once), and its people can't change server keys.
            if !onCloud {
            try await server.saveKey("GOOGLE_DESKTOP_CLIENT_ID", value: client.id)
            try await server.saveKey("GOOGLE_DESKTOP_CLIENT_SECRET", value: client.secret)
            }
        } catch {
            // An older server doesn't know these key names yet.
            return "Your server needs an update before Google can connect in one click. Update it in Settings › Server."
        }
        do {
            let answer = try await GoogleSignIn.authorize(clientID: client.id)
            defer { NSApp.activate() } // back from the browser, so the result (or the problem) is seen
            googleAccount = try await server.googleExchange(code: answer.code, verifier: answer.verifier, redirect: answer.redirect)
            return nil
        } catch is CancellationError {
            return nil
        } catch let problem as GoogleSignIn.Problem {
            return problem.message
        } catch let problem as BlinkServer.ChatProblem {
            return problem.message
        } catch {
            return "Couldn't connect Google. Check your connection and try again."
        }
    }
    #endif

    /// Google's consent page, to open in the browser, or a problem to show.
    func googleConnectURL() async -> (url: URL?, problem: String?) {
        guard let server else { return (nil, "Connect to your server first.") }
        do { return (try await server.googleConnectURL(), nil) }
        catch let problem as BlinkServer.ChatProblem { return (nil, problem.message) }
        catch { return (nil, "Couldn't reach your server. Check your connection.") }
    }

    /// People from your mail, newest first, for the invite field.
    var knownPeople: [(name: String, email: String)] {
        var seen = Set<String>()
        return emails.compactMap { mail in
            let key = mail.senderKey
            guard key.contains("@"), seen.insert(key).inserted else { return nil }
            return (mail.fromName, key)
        }
    }

    /// Copies the Meet link, says it's set, and shows the meeting in the agenda.
    private func meetMade(_ link: URL?, at start: Date) {
        if let link {
            #if os(macOS)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(link.absoluteString, forType: .string)
            #else
            UIPasteboard.general.string = link.absoluteString
            #endif
        }
        let when = start.formatted(.dateTime.weekday(.abbreviated).hour().minute())
        announce("Meet set for \(when)\(link == nil ? "" : " · link copied")")
        Task { await reloadAgenda() }
    }

    /// Proposes the meeting, asks for Touch ID, then the server creates it. Returns a problem to show, or nil when done.
    func createMeet(_ draft: MeetDraft) async -> String? {
        #if os(macOS)
        if let googleCalendar {
            // The notch edition books it straight with Google; pressing Create & Invite on the card is the approval.
            guard googleAccount != nil else { return "Connect Google in Settings › Calendar to make Meet calls." }
            creatingMeet = true
            defer { creatingMeet = false }
            do {
                let link = try await googleCalendar.createMeet(title: draft.title, start: draft.start, minutes: draft.minutes, guests: draft.guests)
                meetDraft = nil
                meetMade(link, at: draft.start)
                return nil
            } catch let problem as GoogleCalendar.Problem {
                return problem.message
            } catch {
                return "Couldn't make the Meet call. Check your connection and try again."
            }
        }
        #endif
        guard let server else { return "Connect to your server first." }
        creatingMeet = true
        defer { creatingMeet = false }
        var proposed: BlinkAction?
        do {
            let action: BlinkAction
            if let approved = approvedMeet, approved.draft == draft {
                action = approved.action
            } else {
                // The card changed after an approval that didn't go through: retire that one, ask again for this one.
                if let stale = approvedMeet { try? await server.setStatus("declined", for: stale.action); approvedMeet = nil }
                let new = try await server.proposeMeet(title: draft.title, start: draft.start, minutes: draft.minutes,
                                                       timeZone: TimeZone.current.identifier, guests: draft.guests)
                proposed = new
                try await server.approveRed(new)
                proposed = nil
                approvedMeet = (draft, new)
                action = new
            }
            let result = try await server.createMeet(action)
            approvedMeet = nil
            meetDraft = nil
            meetMade(result.meetURL, at: draft.start)
            return nil
        } catch {
            // Not approved (cancelled or failed before Touch ID): drop the proposal so no card is left waiting.
            if let proposed { try? await server.setStatus("declined", for: proposed) }
            if let problem = error as? ApprovalKey.Problem { return problem == .cancelled ? nil : problem.message }
            if let problem = error as? BlinkServer.MeetProblem {
                if problem.spent { approvedMeet = nil }
                return problem.message
            }
            if let problem = error as? BlinkServer.ChatProblem { return problem.message }
            return "That didn't work. Check your connection and try again."
        }
    }

    // MARK: Money (Phase 7, first slice): spends typed in, sorted by the AI, monthly limits per category

    private(set) var spends: [Spend] = []
    private(set) var accounts: [MoneyAccount] = []
    /// iPhones (Shortcuts automations) that send Apple Pay taps to the server.
    private(set) var captureTokens: [CaptureToken] = []
    private(set) var budgets: [Budget] = []
    /// Rent, phone, subscriptions: the same amount every month. Empty on a server without the table yet.
    private(set) var fixedBills: [FixedBill] = []
    /// Money that came in this month and last, and the income that comes every month. Empty on an older server.
    private(set) var income: [Income] = []
    private(set) var incomePlans: [IncomePlan] = []
    private(set) var moneyProblem: String?
    private(set) var sortingSpends = false
    /// Spending typed in the bar and sorted by Blink, waiting on the Money page to be checked and saved.
    var spendDrafts: [SpendDraft] = []

    /// This month and last, so the page can compare.
    /// A new capture link for one iPhone; the token is shown once (only its hash is stored).
    func makeCaptureLink(name: String) async -> String? {
        guard let server, email != nil else {
            moneyProblem = "Sign in to your server first (Settings › Server)."
            return nil
        }
        moneyProblem = nil // an older money problem isn't about this link
        do {
            let token = try await server.makeCaptureToken(name: name)
            captureTokens = (try? await server.captureTokens()) ?? captureTokens
            return token
        } catch {
            moneyProblem = "Couldn't make a capture link. Check your connection."
            return nil
        }
    }

    func removeCaptureLink(_ token: CaptureToken) async {
        guard let server else { return }
        do {
            try await server.deleteCaptureToken(token)
            captureTokens.removeAll { $0.id == token.id }
        } catch {
            moneyProblem = "Couldn't remove that link. Check your connection."
        }
    }

    var captureEndpoint: URL? { server.map { CaptureToken.endpoint(for: $0.config) } }

    /// Limits reached (80%, then over) and last week's spending, said once each in the notch (Concerned eyes for limits).
    private func tellMoneyNews() {
        let defaults = UserDefaults.standard
        let told = Set(defaults.stringArray(forKey: "money.told") ?? [])
        let month = MoneyMath.month(of: HabitDay.key(.now))
        let alerts = MoneyAlerts.crossed(spends, budgets: budgets, month: month, told: told)
        let week = MoneyAlerts.lastWeek(spends, today: .now).flatMap { told.contains($0.key) ? nil : $0 }
        guard !alerts.isEmpty || week != nil else { return }
        // One notice for all of it: two set back to back could be seen as one.
        let lines = alerts.prefix(2).map(\.text) + (alerts.isEmpty ? [week?.text].compactMap { $0 } : [])
        announce(lines.joined(separator: " "), failed: !alerts.isEmpty)
        // Only what was shown counts as said: a third limit comes on the next sync; the week waits for a day without alerts.
        let said = alerts.prefix(2).map(\.key) + (alerts.isEmpty ? [week?.key].compactMap { $0 } : [])
        defaults.set(MoneyAlerts.remember(told, adding: said, month: month), forKey: "money.told")
    }

    func loadMoney() async {
        guard let server, email != nil, has(.money) else { return }
        do {
            // This month and last for the charts; balances are added up by the server, however old.
            let lastMonth = Calendar.current.date(byAdding: .month, value: -1, to: .now) ?? .now
            let since = MoneyMath.month(of: HabitDay.key(lastMonth)) + "-01"
            async let spent = server.spends(since: since)
            async let limits = server.budgets()
            async let list = server.accounts()
            let recent: [Spend]
            (recent, budgets, accounts) = try await (spent, limits, list)
            merge(recent, from: since, before: nil)
            // Optional: a server without the capture or bills table yet (older install) still shows its money.
            captureTokens = (try? await server.captureTokens()) ?? []
            fixedBills = (try? await server.fixedBills()) ?? []
            if await addDueBills() { merge(try await server.spends(since: since), from: since, before: nil); await reloadAccounts() }
            incomePlans = (try? await server.incomePlans()) ?? []
            if await addDueIncome() { await reloadAccounts() }
            income = (try? await server.income(since: since)) ?? []
            tellMoneyNews()
        } catch {
            // Never show €0 as if nothing was spent.
            moneyProblem = "Can't load your spending right now. Check your connection."
        }
    }

    /// Adds the spend of every fixed bill whose day has come this month (or last); true when any was added.
    private func addDueBills() async -> Bool {
        guard let server else { return false }
        var added = false
        for (bill, day) in MoneyMath.due(fixedBills, today: HabitDay.key(.now)) {
            // Entered at the start of its day: a balance set later that day already has it taken off.
            let entered = HabitDay.date(fromKey: day).map { Calendar.current.startOfDay(for: $0) } ?? .now
            do { try await server.addSpend(of: bill, on: day, enteredAt: entered) } catch { continue } // next load retries
            if let i = fixedBills.firstIndex(where: { $0.id == bill.id }) { fixedBills[i].addedThrough = String(day.prefix(7)) }
            added = true
        }
        return added
    }

    /// Adds the income of every recurring income whose day has come this month (or last); true when any was added.
    private func addDueIncome() async -> Bool {
        guard let server else { return false }
        var added = false
        for (plan, day) in MoneyMath.due(incomePlans, today: HabitDay.key(.now)) {
            let entered = HabitDay.date(fromKey: day).map { Calendar.current.startOfDay(for: $0) } ?? .now
            do { try await server.addIncome(of: plan, on: day, enteredAt: entered) } catch { continue } // next load retries
            if let i = incomePlans.firstIndex(where: { $0.id == plan.id }) { incomePlans[i].addedThrough = String(day.prefix(7)) }
            added = true
        }
        return added
    }

    /// Saves money that came in once (new or changed). True when saved.
    @discardableResult
    func saveIncome(_ entry: Income) async -> Bool {
        guard let server else { return false }
        moneyProblem = nil
        do {
            try await server.save(entry)
            if let i = income.firstIndex(where: { $0.id == entry.id }) { income[i] = entry } else { income.append(entry) }
            income.sort { $0.receivedOn > $1.receivedOn }
            await reloadAccounts()
            return true
        } catch {
            moneyProblem = serverBehind ? "Update your server (Settings › Server) to add income." : "Couldn't save that income. Try again in a moment."
            return false
        }
    }

    func deleteIncome(_ entry: Income) async {
        guard let server else { return }
        do { try await server.delete(entry) } catch {
            moneyProblem = "Couldn't delete that income. Check your connection."
            return
        }
        income.removeAll { $0.id == entry.id }
        await reloadAccounts()
        offerUndo("Deleted income: \(entry.note)") { [weak self] in await self?.saveIncome(entry) }
    }

    /// Adds or changes a recurring income. A new one starts with its next day, unless `includeThisMonth` (its day has
    /// passed and this month's already came in): then this month's is added now. `restoring` puts a deleted one back.
    @discardableResult
    func saveIncomePlan(_ plan: IncomePlan, includeThisMonth: Bool = false, restoring: Bool = false) async -> Bool {
        guard let server else { return false }
        moneyProblem = nil
        let old = incomePlans.first { $0.id == plan.id }
        let starts = !restoring && (old == nil || (old?.paused == true && !plan.paused))
        var saving = starts ? MoneyMath.startingNow(plan, today: HabitDay.key(.now)) : plan
        if starts, includeThisMonth { saving.addedThrough = MoneyMath.previous(month: MoneyMath.month(of: HabitDay.key(.now))) }
        do {
            try await server.save(saving, withAddedThrough: starts || restoring)
            if let i = incomePlans.firstIndex(where: { $0.id == plan.id }) { incomePlans[i] = saving } else { incomePlans.append(saving) }
            incomePlans.sort { $0.day < $1.day }
            if await addDueIncome() { await loadMoney() }
            return true
        } catch {
            moneyProblem = serverBehind ? "Update your server (Settings › Server) to add income." : "Couldn't save that income. Try again in a moment."
            return false
        }
    }

    /// Stops a recurring income; what it already added stays. Undo brings it back.
    func deleteIncomePlan(_ plan: IncomePlan) async {
        guard let server else { return }
        do { try await server.delete(plan) } catch {
            moneyProblem = "Couldn't delete that income. Check your connection."
            return
        }
        incomePlans.removeAll { $0.id == plan.id }
        offerUndo("Stopped income: \(plan.note)") { [weak self] in await self?.saveIncomePlan(plan, restoring: true) }
    }

    /// Adds or changes a fixed bill. A new or resumed one starts with its next day, so a payment already made this
    /// month isn't added twice; `restoring` puts a deleted bill back as it was. True when saved.
    @discardableResult
    func saveBill(_ bill: FixedBill, restoring: Bool = false) async -> Bool {
        guard let server else { return false }
        moneyProblem = nil
        let old = fixedBills.first { $0.id == bill.id }
        let starts = !restoring && (old == nil || (old?.paused == true && !bill.paused))
        let saving = starts ? MoneyMath.startingNow(bill, today: HabitDay.key(.now)) : bill
        do {
            try await server.save(saving, withAddedThrough: starts || restoring)
            if let i = fixedBills.firstIndex(where: { $0.id == bill.id }) { fixedBills[i] = saving } else { fixedBills.append(saving) }
            fixedBills.sort { $0.day < $1.day }
            if await addDueBills() { await loadMoney() }
            return true
        } catch {
            moneyProblem = serverBehind ? "Update your server (Settings › Update Server) to add fixed bills."
                : "Couldn't save that bill. Try again in a moment."
            return false
        }
    }

    /// Stops the bill; spends it already added stay. Undo brings the bill back.
    func deleteBill(_ bill: FixedBill) async {
        guard let server else { return }
        do { try await server.delete(bill) } catch {
            moneyProblem = "Couldn't delete that bill. Check your connection."
            return
        }
        fixedBills.removeAll { $0.id == bill.id }
        offerUndo("Deleted bill: \(bill.note)") { [weak self] in await self?.saveBill(bill, restoring: true) }
    }

    /// An earlier month ("2026-08") and the one before it, for the Money page's month picker and its comparison.
    func loadSpends(around month: String) async {
        guard let server, email != nil else { return }
        let since = MoneyMath.previous(month: month) + "-01", before = MoneyMath.next(month: month) + "-01"
        do { merge(try await server.spends(since: since, before: before), from: since, before: before) } catch {
            moneyProblem = "Can't load that month right now. Check your connection."
        }
        // Its income too, so the month's "in · spent" line isn't missing money that came in.
        if let older = try? await server.income(since: since) {
            let known = Set(older.map(\.id))
            income = (older + income.filter { !known.contains($0.id) }).sorted { $0.receivedOn > $1.receivedOn }
        }
    }

    private func merge(_ fresh: [Spend], from since: String, before: String?) {
        spends = MoneyMath.merge(fresh, into: spends, from: since, before: before)
    }

    /// The AI's reading of what was typed; empty (with a problem) when it found nothing.
    func sortSpends(_ text: String) async -> [SpendDraft] {
        guard let server else { return [] }
        sortingSpends = true
        defer { sortingSpends = false }
        moneyProblem = nil
        do { return try await server.sortSpends(text, today: HabitDay.key(.now)) }
        catch let problem as BlinkServer.ChatProblem { moneyProblem = problem.message }
        catch { moneyProblem = "Can't reach your server right now." }
        return []
    }

    @discardableResult
    func addSpends(_ drafts: [SpendDraft]) async -> [Spend]? {
        guard let server else { return nil }
        moneyProblem = nil
        do {
            let saved = try await server.add(drafts)
            spends = (saved + spends).sorted { $0.spentOn > $1.spentOn }
            await reloadAccounts()
            return saved
        } catch {
            moneyProblem = "Couldn't save. Check your connection and try again."
            return nil
        }
    }

    func saveSpend(_ spend: Spend) async {
        guard let server, let i = spends.firstIndex(where: { $0.id == spend.id }) else { return }
        moneyProblem = nil
        let before = spends[i]
        spends[i] = spend
        spends.sort { $0.spentOn > $1.spentOn } // a new day moves it in the list
        do { try await server.save(spend); await reloadAccounts() } catch {
            if let j = spends.firstIndex(where: { $0.id == spend.id }) { spends[j] = before }
            moneyProblem = "Couldn't save that change. Check your connection."
        }
    }

    func deleteSpend(_ spend: Spend) async {
        guard let server else { return }
        moneyProblem = nil
        spends.removeAll { $0.id == spend.id }
        do { try await server.delete(spend); await reloadAccounts() } catch {
            spends.append(spend)
            spends.sort { $0.spentOn > $1.spentOn }
            moneyProblem = "Couldn't delete that. Check your connection."
            return
        }
        offerUndo("Deleted: \(spend.note.isEmpty ? spend.category.title : spend.note)") { [weak self] in
            guard let self else { return }
            do {
                try await server.restore(spend)
                spends = MoneyMath.merge([spend], into: spends, from: spend.spentOn, before: spend.spentOn) // adds it, keeps the rest
                await reloadAccounts()
            } catch {
                moneyProblem = "Couldn't bring it back. Check your connection."
            }
        }
    }

    /// Balances change with every spend; the server adds them up.
    private func reloadAccounts() async {
        guard let server, email != nil, let list = try? await server.accounts() else { return }
        accounts = list
    }

    func addAccount(name: String, kind: MoneyAccount.Kind, balance: Decimal) async {
        guard let server else { return }
        moneyProblem = nil
        do {
            let account = try await server.addAccount(name: name, kind: kind, balance: balance, isDefault: accounts.isEmpty)
            accounts.append(account)
        } catch {
            moneyProblem = "Couldn't add the account. Is the name already used?"
        }
    }

    func setBalance(_ balance: Decimal, of account: MoneyAccount) async {
        guard let server else { return }
        moneyProblem = nil
        do {
            let updated = try await server.setBalance(balance, of: account)
            if let i = accounts.firstIndex(where: { $0.id == account.id }) { accounts[i] = updated }
        } catch {
            moneyProblem = "Couldn't update the balance. Check your connection."
        }
    }

    func makeDefault(_ account: MoneyAccount) async {
        guard let server else { return }
        moneyProblem = nil
        do {
            try await server.makeDefault(account)
            for i in accounts.indices { accounts[i].isDefault = accounts[i].id == account.id }
        } catch {
            moneyProblem = "Couldn't change the default account. Check your connection."
            await reloadAccounts() // the first step may have cleared the old default
        }
    }

    func deleteAccount(_ account: MoneyAccount) async {
        guard let server else { return }
        moneyProblem = nil
        do {
            try await server.deleteAccount(account)
            accounts.removeAll { $0.id == account.id }
            for i in spends.indices where spends[i].accountID == account.id { spends[i].accountID = nil }
        } catch {
            moneyProblem = "Couldn't delete the account. Check your connection."
        }
    }

    /// Sets (or with nil, removes) a category's monthly limit.
    func setLimit(_ limit: Decimal?, for category: SpendCategory) async {
        guard let server else { return }
        moneyProblem = nil
        do {
            try await server.setLimit(limit, for: category)
            budgets.removeAll { $0.category == category }
            if let limit { budgets.append(Budget(category: category, monthlyLimit: limit)) }
        } catch {
            moneyProblem = "Couldn't save the limit. Check your connection."
        }
    }

    // MARK: Mail (Phase 5): the server checks every 5 minutes; this reads what it found

    private(set) var emails: [EmailMessage] = []
    private(set) var mailStates: [MailState] = []
    private(set) var mailProblem: String?
    private(set) var syncingMail = false
    private(set) var draftingMail: Set<String> = []
    private var mailWatch: Task<Void, Never>?

    var importantMail: [EmailMessage] { emails.filter { $0.triage == .important } }
    /// Someone wrote personally and expects an answer; not drafted or done yet.
    var awaitingReply: [EmailMessage] { emails.filter { $0.needsReply && ($0.status == .new || $0.status == .seen) } }

    func loadMail() async {
        guard let server, email != nil, has(.mail) else { return }
        if let list = try? await server.emails() { emails = list }
        if let states = try? await server.mailStates() { mailStates = states }
        await loadOutbox()
        // Pick up the server's 5-minute checks while the app runs (one small query each time).
        if mailWatch == nil {
            mailWatch = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(300))
                    await self?.loadMail()
                }
            }
        }
    }

    func syncMail() async {
        guard let server, has(.mail), !syncingMail else { return }
        syncingMail = true
        defer { syncingMail = false }
        mailProblem = nil
        do { try await server.syncMail() }
        catch let problem as BlinkServer.ChatProblem { mailProblem = problem.message }
        catch { mailProblem = "Can't reach your server right now." }
        await loadMail()
    }

    /// A reply open for review before sending; `sendAt` nil means "send now".
    struct Review: Identifiable {
        var draft: MailDraft
        var sendAt: Date?
        let sender: String
        var id: String { draft.messageID }
    }
    var reviewing: Review?
    /// Approved mail waiting for its time, and the one counting down to its send time.
    private(set) var outbox: [BlinkAction] = []
    private(set) var sendingNow: BlinkAction?
    private var sendCountdown: Task<Void, Never>?

    /// Opens the reply for review: Blink's earlier draft if there is one (with edits made in Apple Mail), else a new one.
    /// `reuse: false` always writes a fresh reply into Drafts (it shows in Apple Mail).
    func reviewReply(to message: EmailMessage, note: String = "", sendAt: Date? = nil, reuse: Bool? = nil) async {
        guard let server, !draftingMail.contains(message.id) else { return }
        draftingMail.insert(message.id)
        defer { draftingMail.remove(message.id) }
        mailProblem = nil
        do {
            let draft = try await server.draftReply(to: message, note: note, reuse: reuse ?? (note.isEmpty && message.status == .drafted))
            if let i = emails.firstIndex(where: { $0.id == message.id }) { emails[i].status = .drafted }
            openPage = "inbox"
            #if os(macOS)
            // Approved from the notch: bring the window forward so the review sheet is seen.
            showWindow()
            #endif
            reviewing = Review(draft: draft, sendAt: sendAt.flatMap { $0 > .now ? $0 : nil }, sender: message.sender)
        } catch let problem as BlinkServer.ChatProblem {
            mailProblem = problem.message
        } catch {
            mailProblem = "Can't reach your server right now."
        }
    }

    /// Sends the reviewed reply after Touch ID: now (after a chance to cancel) or at its time. Returns a
    /// problem to show in the review sheet, or nil when it's on its way.
    func send(_ review: Review) async -> String? {
        guard let server else { return "Sign in first." }
        // 20 s, not 10: Touch ID can take a while, and the cancel window counts from this signed time.
        let at = review.sendAt ?? .now.addingTimeInterval(20)
        let when = review.sendAt.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "now"
        do {
            let action = try await server.proposeSend(review.draft, at: at, title: "Send reply to \(review.sender)?",
                                                       summary: "\(review.draft.subject) · \(when)")
            do {
                try await server.approveRed(action)
            } catch {
                // No half-approved sends left behind: the sheet stays open to try again.
                try? await server.setStatus("declined", for: action)
                if let problem = error as? ApprovalKey.Problem { return problem.message }
                throw error
            }
            reviewing = nil
            if let i = emails.firstIndex(where: { $0.id == review.draft.emailID }) { emails.remove(at: i) }
            await afterSendApproved(action, now: review.sendAt == nil)
            return nil
        } catch {
            return "Couldn't send. Check your connection and try again."
        }
    }

    /// After Touch ID: "Sending… Cancel" until the signed send time, then hand it to the server; scheduled mail just joins the outbox.
    private func afterSendApproved(_ action: BlinkAction, now: Bool = true) async {
        await loadOutbox()
        guard now, let server else { return }
        sendingNow = action
        sendCountdown = Task { [weak self] in
            // The server sends nothing before send_at, so wait for it (plus 1 s for clock drift), however long Touch ID took.
            let wait = (action.payload.sendAt ?? .now).timeIntervalSinceNow + 1
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            guard !Task.isCancelled else { return }
            self?.sendingNow = nil
            try? await server.sendDueMail()
            await self?.loadOutbox()
            await self?.loadActivity()
        }
    }

    func loadOutbox() async {
        guard let server, email != nil, let list = try? await server.outbox() else { return }
        outbox = list
    }

    /// Stops a send that hasn't gone yet (the countdown or a scheduled one).
    func cancelSend(_ action: BlinkAction) async {
        guard let server else { return }
        if sendingNow?.id == action.id { sendCountdown?.cancel(); sendingNow = nil }
        do {
            if try await !server.cancelSend(action) {
                mailProblem = "Too late to cancel: it's already sending."
            }
        } catch {
            mailProblem = "Couldn't cancel. Check your connection."
        }
        await loadOutbox()
        await loadMail()
    }

    /// What Blink has learned about senders, for Settings › Privacy.
    private(set) var senderRules: [BlinkServer.SenderRule] = []
    private(set) var rulesProblem: String?

    func loadSenderRules() async {
        guard let server else { return }
        do {
            senderRules = try await server.senderRules()
            rulesProblem = nil
        } catch {
            rulesProblem = "Couldn't load what Blink has learned. Check your connection."
        }
    }

    func forget(_ rule: BlinkServer.SenderRule) async {
        guard let server else { return }
        let before = senderRules
        senderRules.removeAll { $0.id == rule.id }
        do { try await server.forget(rule: rule) } catch {
            senderRules = before
            rulesProblem = "Couldn't forget that. Check your connection."
        }
    }

    /// The owner corrects Blink: this mail (and everything later from this sender) is important or not.
    func teach(_ verdict: SenderVerdict, for message: EmailMessage) async {
        guard let server, let i = emails.firstIndex(where: { $0.id == message.id }) else { return }
        let before = emails
        let triage: EmailMessage.Triage = verdict == .important ? .important : .newsletter
        for j in emails.indices where emails[j].senderKey == message.senderKey { emails[j].triage = triage }
        do {
            let earlier = try await server.teach(verdict, for: emails[i])
            offerUndo(verdict == .important ? "Mail from \(message.sender) will show as important" : "Mail from \(message.sender) won't show as important") { [weak self] in
                guard let self else { return }
                // Only this sender's mail goes back to how it was sorted; anything changed since stays.
                let changed = before.filter { $0.senderKey == message.senderKey }
                for old in changed { if let j = emails.firstIndex(where: { $0.id == old.id }) { emails[j].triage = old.triage } }
                do { try await server.forget(senderKey: message.senderKey, restoring: changed, rule: earlier) } catch {
                    mailProblem = "Couldn't undo that. Check your connection."
                }
            }
        } catch {
            emails = before
            mailProblem = "Couldn't save that. Check your connection."
        }
    }

    // shortcut: session-only, so a step saved before a relaunch can be added again; persist when duplicates are reported.
    /// Next steps already saved this session ("<mail id>#<index>"), so a chip shows "Added" instead of adding twice.
    private(set) var savedSteps: Set<String> = []

    /// Turns a next step from a mail into the real thing, at once and with Undo (§36.4 green tier): an event in the
    /// owner's own calendar (never with guests), a reminder, a task or a note. Each one says which mail it came from.
    func save(_ step: MailAction, from message: EmailMessage, index: Int) async {
        let key = "\(message.id)#\(index)"
        guard !savedSteps.contains(key) else { return }
        // Claimed first, so a double tap (or the notch and the window at once) adds it only once.
        savedSteps.insert(key)
        let when: (Date?) -> String = { $0.map { " · \($0.formatted(.dateTime.weekday(.abbreviated).day().month().hour().minute()))" } ?? "" }
        // The call link (Webex, Zoom, Meet, Teams…) from the whole mail: an event gets it as its Join link, a task or note
        // keeps it in its text. Only known call services count; the mail is read now and not kept. No link (or no
        // connection): it's added anyway.
        let join = step.kind == .event || step.kind == .task ? AgendaEvent.meetingLink(in: try? await server?.readMail(message)) : nil
        let from = [message.sourceLine + (message.receivedAt.map { " · \($0.formatted(date: .abbreviated, time: .shortened))" } ?? ""),
                    join.map { "Join: \($0.absoluteString)" }, message.mailURL.map { "Open the mail: \($0.absoluteString)" }]
            .compactMap { $0 }.joined(separator: "\n")
        switch step.kind {
        case .event:
            guard let start = step.start else {
                savedSteps.remove(key)
                mailProblem = "That date doesn't exist on the calendar. Add the event yourself."
                return
            }
            guard calendarAccess == .granted else {
                savedSteps.remove(key)
                mailProblem = "Turn on Calendars for Blink in System Settings › Privacy & Security › Calendars."
                return
            }
            do {
                let id = try await calendarReader.addEvent(step.title, start: start, end: step.finish, allDay: step.allDay,
                                                           location: step.where, notes: from, url: join ?? message.mailURL)
                await reloadAgenda()
                offerUndo("Added to Calendar: \(step.title)\(when(start))\(join == nil ? "" : " · with Join link")") { [weak self] in
                    do { try await self?.calendarReader.deleteEvent(id: id) } catch {
                        self?.mailProblem = "Couldn't remove that event. Delete it in Calendar."
                    }
                    self?.savedSteps.remove(key)
                    await self?.reloadAgenda()
                }
            } catch {
                savedSteps.remove(key)
                mailProblem = "Couldn't add that to your calendar. Check that Calendars is allowed for Blink."
                return
            }
        case .deadline:
            guard calendarAccess == .granted else {
                savedSteps.remove(key)
                mailProblem = "Turn on Reminders for Blink in System Settings › Privacy & Security › Reminders."
                return
            }
            // A day-only deadline reminds at 9:00 that morning, so it actually rings.
            let due = step.allDay ? step.start.flatMap { Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: $0) } : step.start
            do {
                let id = try await calendarReader.addReminder(step.title, due: due, notes: from, url: message.mailURL)
                await reloadAgenda()
                offerUndo("Reminder added: \(step.title)\(when(due))") { [weak self] in
                    await self?.writeReminder { try await self?.calendarReader.deleteReminder(id: id) }
                    self?.savedSteps.remove(key)
                }
            } catch {
                savedSteps.remove(key)
                mailProblem = "Couldn't add that reminder. Check that Reminders is allowed for Blink."
                return
            }
        case .task, .note:
            // A note says when it's about, if the mail gave a date; a day-only task is due at 9:00 that morning.
            let about = step.kind == .note ? step.start.map { "When\(when($0))\n" } ?? "" : ""
            let item = create(step.kind == .task ? .task : .note, title: step.title, body: about + from,
                              due: step.kind == .task ? (step.allDay ? step.start.flatMap { Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: $0) } : step.start) : nil)
            offerUndo("\(step.kind == .task ? "Task added" : "Saved to Notes"): \(step.title)") { [weak self] in
                guard let self, let current = self.items.first(where: { $0.id == item.id }) else { return }
                await self.delete(current)
                self.savedSteps.remove(key)
            }
        }
    }

    /// The full text for the reading pane; marks the mail seen. Throws a message to show.
    func read(_ message: EmailMessage) async throws -> String {
        guard let server else { throw CancellationError() }
        if message.status == .new { await setStatus(.seen, of: message) }
        return try await server.readMail(message)
    }

    /// Done for one mail or many at once (bulk), with one Undo that puts them all back as they were.
    func finish(_ messages: [EmailMessage]) async {
        guard let server, !messages.isEmpty else { return }
        let ids = Set(messages.map(\.id))
        let before = emails
        emails.removeAll { ids.contains($0.id) }
        do {
            try await server.setStatus(.done, ids: Array(ids))
            offerUndo(messages.count == 1 ? "Cleared: \(messages[0].subject)" : "\(messages.count) emails cleared") { [weak self] in
                guard let self else { return }
                let back = before.filter { ids.contains($0.id) }
                do {
                    for status in Set(back.map(\.status)) {
                        try await server.setStatus(status, ids: back.filter { $0.status == status }.map(\.id))
                    }
                } catch {
                    mailProblem = "Couldn't bring those emails back. Check your connection."
                }
                // Only these come back; anything done or arrived since stays as it is now.
                emails = (emails.filter { !ids.contains($0.id) } + back)
                    .sorted { ($0.receivedAt ?? $0.createdAt) > ($1.receivedAt ?? $1.createdAt) }
            }
        } catch {
            emails = before
            mailProblem = "Couldn't update those emails. Check your connection."
        }
    }

    func setStatus(_ status: EmailMessage.Status, of message: EmailMessage) async {
        guard let server, let i = emails.firstIndex(where: { $0.id == message.id }) else { return }
        let before = emails[i]
        if status == .done { emails.remove(at: i) } else { emails[i].status = status }
        do { try await server.setStatus(status, of: message) } catch {
            if status == .done { emails.insert(before, at: min(i, emails.count)) } else if let j = emails.firstIndex(where: { $0.id == message.id }) { emails[j] = before }
            mailProblem = "Couldn't update that email. Check your connection."
        }
    }

    // MARK: Model choice (Settings, Blink panel, Content page share this)

    /// Feature ("chat", "content") → model id, from the profile on the server.
    private(set) var modelPrefs: [String: String] = [:]
    private(set) var modelProblem: String?

    /// Paid models (Claude, OpenRouter) stop at these many dollars a day and a month; free Groq models keep working.
    /// nil: the server's default ($1 a day, $10 a month).
    private(set) var aiCaps = BlinkServer.AICaps()
    /// Whether `aiCaps` came from the server; until then the pickers can't save.
    private(set) var capsLoaded = false

    func loadModelPrefs() async {
        guard let server, email != nil, let prefs = try? await server.modelPrefs() else { return }
        modelPrefs = prefs
        // A failed read keeps what's shown: saving a guess would wipe the other limit (settings is written whole).
        if let caps = try? await server.aiCaps() {
            aiCaps = caps
            capsLoaded = true
            defer { Task { await routeModels() } }
            UserDefaults.standard.set(caps.name, forKey: AssistantName.key) // the app's labels read it from here
        }
    }

    /// Words speech-to-text should spell right: the owner's own list (Settings › Shortcuts), the assistant's name, Blink,
    /// and their Spaces' names.
    var dictationWords: String {
        let own = UserDefaults.standard.string(forKey: "dictation.words") ?? ""
        // Not Space titles: names like "@name social" aren't said aloud, and the tidy-up would tack them onto dictation.
        return [own, AssistantName.current, "Blink"].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// Renames the assistant everywhere: the app's labels at once, and the server (chat and voice commands use it).
    /// Returns false when the server didn't save it (the name is then back as it was).
    @discardableResult
    func setAssistantName(_ name: String) async -> Bool {
        var caps = aiCaps
        caps.name = name == AssistantName.standard ? nil : name
        UserDefaults.standard.set(caps.name, forKey: AssistantName.key)
        await setAICaps(caps)
        guard aiCaps == caps else {
            UserDefaults.standard.set(aiCaps.name, forKey: AssistantName.key) // not saved: back as it was
            return false
        }
        return true
    }

    func setAICaps(_ caps: BlinkServer.AICaps) async {
        guard let server else { return }
        let before = aiCaps
        aiCaps = caps
        do {
            try await server.setAICaps(caps)
            modelProblem = nil // an earlier failure is fixed now
        } catch {
            aiCaps = before
            modelProblem = "Couldn't save that. Check your connection and try again."
        }
    }

    /// A page for the window to show (from the notch's "Open" buttons); MainWindow clears it once shown.
    var openPage: String?
    /// A Space table to start a new bulk mail from (its menu's "Bulk Mail to These People…"); Bulk Mail opens with it picked.
    var bulkFromTable: String?
    /// A blink://signin link macOS handed to Blink (the sign-in finished in another browser tab).
    var openedSignin: URL?

    /// Picked "Apple Intelligence · on this Mac" for chat. Kept on this device: the server's chat setting stays a server
    /// model, because mail drafts read it.
    private var onDevicePicked = UserDefaults.standard.bool(forKey: "chat.onDevice") {
        didSet { UserDefaults.standard.set(onDevicePicked, forKey: "chat.onDevice") }
    }

    func model(for feature: String) -> AIModel {
        let id = AIModel.choose(feature: feature, serverPref: modelPrefs[feature], onDevicePicked: onDevicePicked,
                                onDeviceReady: OnDeviceChat.problem == nil, serverReachable: status != .unreachable)
        let chosen = AIModel.all.first { $0.id == id }!
        // Never show a model whose key isn't connected: what it falls back to (on-device for chat when nothing is).
        guard keyStatus != nil, !AIModel.available(for: feature, keys: keyStatus).contains(chosen) else { return chosen }
        return AIModel.fallback(for: feature, keys: keyStatus)
            ?? (feature == "chat" && OnDeviceChat.problem == nil ? AIModel.all.first { $0.id == AIModel.onDeviceID }! : chosen)
    }

    /// Whether a feature has any model that can run (a connected key, or on-device chat).
    func hasModel(for feature: String) -> Bool {
        AIModel.available(for: feature, keys: keyStatus).contains { $0.id != AIModel.onDeviceID || OnDeviceChat.problem == nil }
    }

    /// `byOwner`: picked in a menu, so the router leaves this feature alone from now on.
    func setModel(_ id: String, for feature: String, byOwner: Bool = true) async {
        if feature == "chat" { onDevicePicked = id == AIModel.onDeviceID }
        guard id != AIModel.onDeviceID else { return }
        let picked = pickedModels.union([feature]).sorted().joined(separator: ",") // read before the write below
        await savePrefs { prefs in
            prefs[feature] = id
            if byOwner { prefs["picked"] = picked }
        }
    }

    // MARK: Spaces (ARCHITECTURE §35)

    private(set) var spaces: [Space] = []

    func loadSpaces() async {
        guard let server, email != nil, let list = try? await server.spaces() else { return }
        spaces = list
    }

    /// Adds the space at once; takes it back out if the server refuses.
    func createSpace(_ space: Space) async {
        guard let server else { return }
        spaces.append(space)
        do {
            try await server.save(new: space)
        } catch {
            spaces.removeAll { $0.id == space.id }
            saveProblem = "Couldn't create the space. Check your connection and try again."
        }
    }

    func saveSpace(_ space: Space) async {
        guard let server, let index = spaces.firstIndex(where: { $0.id == space.id }) else { return }
        let before = spaces[index]
        spaces[index] = space
        if before.title != space.title, calendarAccess == .granted {
            try? await calendarReader.renameReminderList(from: before.title, to: space.title)
        }
        do {
            try await server.save(space)
        } catch {
            if let i = spaces.firstIndex(where: { $0.id == space.id }) { spaces[i] = before }
            saveProblem = "Couldn't save the space. Check your connection and try again."
        }
    }

    // MARK: A Space's reminders (its own list in Apple Reminders, named like the Space)

    /// Open reminders per Space id, loaded when its page shows.
    private(set) var spaceReminders: [String: [AgendaReminder]] = [:]

    func loadReminders(for space: Space) async {
        guard calendarAccess == .granted else { return }
        spaceReminders[space.id] = await calendarReader.reminders(inList: space.title)
    }

    /// A reminder in the Space's list (made the first time), with Undo; it syncs to the owner's iPhone like any other.
    /// Returns its id (nil when it couldn't be added).
    @discardableResult
    func addReminder(_ title: String, due: Date?, to space: Space) async -> String? {
        guard calendarAccess == .granted else {
            saveProblem = "Turn on Reminders for Blink in System Settings › Privacy & Security › Reminders."
            return nil
        }
        do {
            let id = try await calendarReader.addReminder(title, due: due, list: space.title)
            await loadReminders(for: space)
            await reloadAgenda()
            offerUndo("Reminder added to \(space.title): \(title)") { [weak self] in
                await self?.writeReminder { try await self?.calendarReader.deleteReminder(id: id) }
                await self?.loadReminders(for: space)
            }
            return id
        } catch {
            saveProblem = "Couldn't add that reminder. Check that Reminders is allowed for Blink."
            return nil
        }
    }

    // MARK: A Space's canvas

    /// The canvas is a large sheet; the project starts in its middle.
    static let canvasSize = CanvasLayout.size
    static let canvasCenter = (x: CanvasLayout.size.width / 2, y: CanvasLayout.size.height / 2)

    private(set) var canvasNodes: [String: [SpaceNode]] = [:]
    private(set) var canvasEdges: [String: [SpaceEdge]] = [:]

    /// Loads the canvas and adds what's missing: the project node, and a node for every task, note and reminder in the
    /// Space that hasn't one yet. Nodes whose thing isn't here are kept, only hidden: the list may just not have
    /// loaded (Reminders off, items still coming), and deleting them would lose their place and links.
    // shortcut: nodes of deleted things stay on the server hidden, a few rows per Space; clean them up when deleting an item if they pile up.
    func loadCanvas(_ space: Space) async {
        guard let server else { return }
        await loadReminders(for: space)
        let loaded: (nodes: [SpaceNode], edges: [SpaceEdge])
        do { loaded = try await server.canvas(of: space.id) } catch {
            // Leaving the Space mid-load cancels it: that's not a problem to show.
            if Task.isCancelled || error is CancellationError || (error as? URLError)?.code == .cancelled { return }
            saveProblem = serverBehind ? "Update your server (Settings › Update Server) to open this canvas."
                : "Couldn't load this Space's canvas. Check your connection and try again."
            return
        }
        // Keep anything added here while the load was on its way.
        let local = canvasNodes[space.id] ?? []
        let nodes = loaded.nodes + local.filter { node in !loaded.nodes.contains { $0.id == node.id || ($0.ref != nil && $0.ref == node.ref) } }
        let edges = loaded.edges + (canvasEdges[space.id] ?? []).filter { edge in !loaded.edges.contains { $0.id == edge.id } }
        var added: [SpaceNode] = []
        if !nodes.contains(where: { $0.kind == .project }) {
            // The project node's id is the Space's own, so two Macs adding it at once make the same row.
            added.append(SpaceNode(id: space.id, spaceID: space.id, kind: .project, x: Self.canvasCenter.x, y: Self.canvasCenter.y, color: space.color))
        }
        canvasNodes[space.id] = nodes + added
        canvasEdges[space.id] = edges
        for node in added { await canvasWrite { try await server.save(node) } }
        canvasLoaded.insert(space.id)
        await addMissingNodes(space)
    }

    /// Spaces whose canvas has loaded; only those get new nodes added (before, the server's nodes aren't known yet).
    private var canvasLoaded: Set<String> = []

    /// A node for every task, note and reminder in the Space that hasn't one yet, e.g. one just approved in chat
    /// or added on another page while the canvas is open.
    func addMissingNodes(_ space: Space, near spot: (x: Double, y: Double) = canvasCenter) async {
        guard canvasLoaded.contains(space.id), let server else { return }
        let nodes = canvasNodes[space.id] ?? []
        let mine = items.filter { $0.spaceID == space.id && $0.status != .archived }
        let wanted: [(SpaceNode.Kind, String)] = mine.map { ($0.type == .note ? .note : .task, $0.id) }
            + (spaceReminders[space.id] ?? []).map { (.reminder, $0.id) }
        var added: [SpaceNode] = []
        for (kind, ref) in wanted where !(nodes + added).contains(where: { $0.ref == ref }) {
            let place = CanvasLayout.onSheet(CanvasLayout.freeSpot(around: spot, taken: nodes + added, radius: 200))
            added.append(SpaceNode(spaceID: space.id, kind: kind, ref: ref, x: place.x, y: place.y, color: kind == .note ? "yellow" : space.color))
        }
        guard !added.isEmpty else { return }
        canvasNodes[space.id] = nodes + added
        do {
            for node in added { try await server.save(node) }
        } catch where BlinkServer.isDuplicate(error) {
            // Another Mac placed it first: take the server's cards instead of showing a problem.
            await loadCanvas(space)
        } catch {
            await canvasWrite { throw error }
        }
    }

    /// A canvas change saved behind the screen; a failure says so instead of quietly snapping back on the next load.
    private func canvasWrite(_ write: () async throws -> Void) async {
        do { try await write() } catch {
            saveProblem = serverBehind ? "Update your server (Settings › Update Server) to save canvas changes."
                : "Couldn't save a change to the canvas. Check your connection and try again."
        }
    }

    // MARK: Cover pictures

    /// Cover pictures by path, kept while Blink runs.
    private(set) var coverImages: [String: NSImage] = [:]

    func loadCover(_ path: String) async {
        guard coverImages[path] == nil, let server, let data = try? await server.file(path), let image = NSImage(data: data) else { return }
        coverImages[path] = image
    }

    /// The owner's own photo as a Space's cover: made at most 2400 pixels wide on the Mac (a cover never needs more,
    /// and the page stays quick), stored in their private folder, and the Space pointed at it.
    func setCoverPicture(from file: URL, for space: Space) async {
        guard let server else { return }
        let access = file.startAccessingSecurityScopedResource()
        defer { if access { file.stopAccessingSecurityScopedResource() } }
        guard let jpeg = await Task.detached(operation: { Self.coverJPEG(from: file) }).value else {
            saveProblem = "That file isn't a picture Blink can use."
            return
        }
        do {
            let stored = try await server.uploadFile(jpeg, name: "cover.jpg", type: "image/jpeg", folder: space.id)
            coverImages[stored.path] = NSImage(data: jpeg)
            let old = space.cover
            var changed = spaces.first { $0.id == space.id } ?? space
            changed.cover = "file:" + stored.path
            await saveSpace(changed)
            if old.hasPrefix("file:") { try? await server.deleteFile(String(old.dropFirst(5))) } // the picture it replaces
        } catch {
            saveProblem = serverBehind ? "Update your server (Settings › Server) to use your own cover pictures." : "Couldn't upload the picture. Check your connection."
        }
    }

    /// Back to a gradient; the picture is removed from the server.
    func removeCoverPicture(of space: Space) async {
        guard var changed = spaces.first(where: { $0.id == space.id }), changed.cover.hasPrefix("file:") else { return }
        let path = String(changed.cover.dropFirst(5))
        changed.cover = "aurora"
        await saveSpace(changed)
        try? await server?.deleteFile(path)
    }

    /// A picture file as a JPEG at most 2400 pixels on its long side, without its location or camera details.
    nonisolated static func coverJPEG(from file: URL) -> Data? {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceThumbnailMaxPixelSize: 2400, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) else { return nil }
        let data = NSMutableData()
        guard let out = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(out, image, [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary)
        return CGImageDestinationFinalize(out) && data.length <= 9_500_000 ? data as Data : nil
    }

    /// One of the page's tables (or one row of it, `row`) shown on the canvas as a card that points at it. Already
    /// there: nothing changes. Lands at the first free spot near the project.
    func showOnCanvas(_ block: SpaceBlock, row: SpaceRow? = nil, in space: Space) async {
        var nodes = canvasNodes[space.id] ?? []
        let ref = row?.id ?? block.id
        guard !nodes.contains(where: { $0.ref == ref && ($0.kind == .block || $0.kind == .card) }) else {
            announce(row == nil ? "That table is already on the canvas." : "That card is already on the canvas.")
            return
        }
        let place = CanvasLayout.onSheet(CanvasLayout.freeSpot(around: Self.canvasCenter, taken: nodes, radius: 320))
        let node = SpaceNode(spaceID: space.id, kind: row == nil ? .block : .card, ref: ref, x: place.x, y: place.y, color: space.color,
                             label: row == nil ? nil : block.id)
        nodes.append(node)
        canvasNodes[space.id] = nodes
        var kept = true
        await canvasWrite { do { try await server?.save(node) } catch { kept = false; throw error } }
        if kept { announce(row == nil ? "On the canvas" : "Card on the canvas") } else { canvasNodes[space.id]?.removeAll { $0.id == node.id } }
    }

    /// Canvas cards pointing at something that's gone from the page (a deleted table or row) go too.
    func removeCanvasCards(pointingAt ref: String, in spaceID: String) async {
        guard let server else { return }
        // A table takes its own card and the cards of its rows (their label is the table).
        for node in (canvasNodes[spaceID] ?? []) where (node.ref == ref && (node.kind == .block || node.kind == .card)) || (node.kind == .card && node.label == ref) {
            if (try? await server.delete(node)) != nil { canvasNodes[spaceID]?.removeAll { $0.id == node.id } }
        }
    }

    /// A new task, note or reminder made on the canvas: the real thing, and its node at `spot` (else the first free spot
    /// near `parent` or the project). It links from `parent`; placed by hand with no parent, it stays on its own.
    @discardableResult
    func addToCanvas(_ kind: SpaceNode.Kind, title: String, due: Date? = nil, in space: Space, linkedFrom parent: SpaceNode? = nil,
                     at spot: (x: Double, y: Double)? = nil) async -> SpaceNode? {
        let ref: String?
        switch kind {
        case .task: ref = create(.task, title: title, due: due, space: space.id).id
        case .note: ref = create(.note, title: title, space: space.id).id
        case .reminder:
            ref = await addReminder(title, due: due, to: space)
        case .project, .image, .post, .heading, .section, .link, .block, .card: ref = nil
        }
        guard let ref else { return nil }
        var nodes = canvasNodes[space.id] ?? []
        let anchor = parent.map { (x: $0.x, y: $0.y) } ?? Self.canvasCenter
        let place = CanvasLayout.onSheet(spot ?? CanvasLayout.freeSpot(around: anchor, taken: nodes, radius: parent == nil ? 300 : 260))
        let node = SpaceNode(spaceID: space.id, kind: kind, ref: ref, x: place.x, y: place.y, color: kind == .note ? "yellow" : space.color)
        nodes.append(node)
        canvasNodes[space.id] = nodes
        await canvasWrite { try await server?.save(node) }
        if let from = parent ?? (spot == nil ? nodes.first(where: { $0.kind == .project }) : nil) { await connect(from, to: node, in: space) }
        return node
    }

    /// Where a node was dropped after dragging; shown at once (no snap back), saved behind.
    func moveNode(_ node: SpaceNode, x: Double, y: Double) {
        guard var nodes = canvasNodes[node.spaceID], let i = nodes.firstIndex(where: { $0.id == node.id }) else { return }
        (nodes[i].x, nodes[i].y) = CanvasLayout.onSheet((x, y))
        canvasNodes[node.spaceID] = nodes
        let moved = nodes[i]
        // shortcut: each drop saves on its own, so two very quick drops can land out of order; queue per node if seen.
        Task { await canvasWrite { try await server?.save(moved) } }
    }

    func recolor(_ node: SpaceNode, to color: String) { change(node) { $0.color = color } }

    /// A section dropped somewhere else, with the cards it carries: the section stays on the sheet and everything shifts
    /// by the same amount, saved in one go so they can't end up split between old and new places.
    func moveSection(_ section: SpaceNode, carrying carried: [SpaceNode], by dx: Double, _ dy: Double) {
        let spot = CanvasLayout.onSheet((section.x + dx, section.y + dy))
        let (sx, sy) = (spot.x - section.x, spot.y - section.y)
        let ids = Set(([section] + carried).map(\.id))
        guard var nodes = canvasNodes[section.spaceID] else { return }
        for i in nodes.indices where ids.contains(nodes[i].id) { (nodes[i].x, nodes[i].y) = (nodes[i].x + sx, nodes[i].y + sy) }
        canvasNodes[section.spaceID] = nodes
        let moved = nodes.filter { ids.contains($0.id) }
        Task { await canvasWrite { try await server?.save(moved) } }
    }

    /// A sticky or image dragged to a new size, its top-left corner staying put.
    func resize(_ node: SpaceNode, width: Double, height: Double) {
        var size = SpaceNode.clamped(width: width, height: height)
        // A heading's height follows its text size; only its width is dragged.
        if node.kind == .heading { size.height = node.size.height }
        let centre = CanvasLayout.onSheet((node.x + (size.width - node.size.width) / 2, node.y + (size.height - node.size.height) / 2))
        let keepsHeight = node.kind == .heading
        change(node) {
            ($0.w, $0.x, $0.y) = (size.width, centre.x, centre.y)
            if !keepsHeight { $0.h = size.height }
        }
    }

    // Standard is stored as 1, not nil: an upsert leaves nil out, so the old size would stay on the server.
    func setTextScale(_ node: SpaceNode, to scale: Double) { change(node) { $0.textScale = scale } }

    /// A link card from a pasted address, titled from the page itself when it can be read (else the site's name).
    func addLink(_ typed: String, in space: Space, at spot: (x: Double, y: Double)) async {
        guard let url = SpaceNode.webAddress(typed) else {
            saveProblem = "That isn't a web address. Paste one like blinkk.app or https://…"
            return
        }
        let title = await Self.pageTitle(url) ?? URL(string: url)?.host()?.replacingOccurrences(of: "www.", with: "") ?? url
        let place = CanvasLayout.onSheet(spot)
        let node = SpaceNode(spaceID: space.id, kind: .link, x: place.x, y: place.y, color: space.color,
                             label: String(String.UnicodeScalarView(title.unicodeScalars.prefix(200))), url: url)
        canvasNodes[space.id, default: []].append(node)
        var kept = true
        await canvasWrite { do { try await server?.save(node) } catch { kept = false; throw error } }
        if !kept { canvasNodes[space.id]?.removeAll { $0.id == node.id } }
    }

    /// A web page's title, read by macOS (LinkPresentation), in at most 5 seconds; nil when it can't be read.
    static func pageTitle(_ url: String) async -> String? {
        #if os(macOS)
        guard let link = URL(string: url) else { return nil }
        let provider = LPMetadataProvider()
        provider.timeout = 5
        return (try? await provider.startFetchingMetadata(for: link))?.title?.trimmingCharacters(in: .whitespacesAndNewlines)
        #else
        return nil
        #endif
    }

    // MARK: Bulk mail (ADR-0003)

    private(set) var campaigns: [MailCampaign] = []
    /// Each bulk mail's contacts and their mails.
    private(set) var bulkRecipients: [String: [MailRecipient]] = [:]
    /// What bulk mail is busy with ("Writing 10 of 30…"), for the progress line.
    private(set) var bulkWorking: String?

    /// Mailboxes Blink can write from: the ones the mail check has seen, in a fixed order.
    var mailAccounts: [String] { ["gmail", "icloud", "uni"].filter { id in mailStates.contains { $0.account == id } } }

    func loadCampaigns() async {
        guard let server, email != nil, let list = try? await server.campaigns() else { return }
        campaigns = list
    }

    func newCampaign(_ campaign: MailCampaign) async -> Bool {
        guard let server else { return false }
        do { try await server.save(campaign) } catch {
            saveProblem = serverBehind ? "Update your server (Settings › Server) to use Bulk Mail." : "Couldn't create the bulk mail. Check your connection."
            return false
        }
        campaigns.insert(campaign, at: 0)
        bulkRecipients[campaign.id] = []
        return true
    }

    func update(_ campaign: MailCampaign) async {
        guard let server, let i = campaigns.firstIndex(where: { $0.id == campaign.id }), campaigns[i] != campaign else { return }
        let before = campaigns[i]
        campaigns[i] = campaign
        do { try await server.save(campaign) } catch {
            if let j = campaigns.firstIndex(where: { $0.id == campaign.id }) { campaigns[j] = before }
            saveProblem = "Couldn't save the bulk mail. Check your connection."
        }
    }

    /// Deletes the bulk mail and its contacts; drafts already in the mailbox stay there.
    func delete(_ campaign: MailCampaign) async {
        guard let server else { return }
        do { try await server.delete(campaign) } catch {
            saveProblem = "Couldn't delete the bulk mail. Check your connection."
            return
        }
        campaigns.removeAll { $0.id == campaign.id }
        bulkRecipients[campaign.id] = nil
    }

    func loadRecipients(_ campaign: MailCampaign) async {
        guard let server, let list = try? await server.recipients(of: campaign.id) else { return }
        bulkRecipients[campaign.id] = list
    }

    /// Reads a pasted list or CSV into the bulk mail, with the deliverability checks (ADR-0003 §3); returns every
    /// problem row so none is dropped silently.
    func addContacts(_ text: String, to campaign: MailCampaign) async -> [String] {
        guard let server else { return ["Not connected to your server."] }
        let blocked = (try? await server.doNotContact()) ?? []
        let (contacts, problems) = ContactList.parse(text, blocked: blocked)
        return await insert(contacts.map { (nil, $0) }, into: campaign, problems: problems)
    }

    /// The bulk mail's Space table rows (with its tag) as contacts: new rows only, so this also refreshes.
    func importFromTable(_ campaign: MailCampaign) async -> [String] {
        guard let server, let blockID = campaign.tableBlock else { return [] }
        guard let rows = try? await server.rows(of: blockID) else { return ["Couldn't read the table. Check your connection."] }
        tableRows[blockID] = rows
        if let spaceID = campaign.spaceID, spaceBlocks[spaceID] == nil, let space = spaces.first(where: { $0.id == spaceID }) { await loadBlocks(space) }
        let columns = spaceBlocks.values.joined().first { $0.id == blockID }?.data.columns ?? []
        let blocked = (try? await server.doNotContact()) ?? []
        var (found, problems) = SpaceTable.contacts(columns: columns, rows: rows, tag: campaign.tag)
        let isBlocked = { (email: String) in blocked.contains(email) || blocked.contains("@" + (email.split(separator: "@").last.map(String.init) ?? "")) }
        problems += found.filter { isBlocked($0.contact.email) }.map { "\($0.contact.email) is on your do-not-mail list." }
        found.removeAll { isBlocked($0.contact.email) }
        // Rows already in this bulk mail are left as they are, quietly: refreshing shouldn't list everyone again.
        let have = Set((bulkRecipients[campaign.id] ?? []).compactMap(\.rowID))
        return await insert(found.filter { !have.contains($0.rowID) }.map { ($0.rowID, $0.contact) }, into: campaign, problems: problems)
    }

    /// New contacts into a bulk mail with the deliverability checks (ADR-0003 §3); returns every problem row.
    private func insert(_ contacts: [(rowID: String?, contact: ContactList.Contact)], into campaign: MailCampaign, problems: [String]) async -> [String] {
        guard let server else { return problems }
        var problems = problems
        let recent = (try? await server.recentlyMailed(except: campaign.id)) ?? []
        let have = Set((bulkRecipients[campaign.id] ?? []).map { $0.email.lowercased() })
        problems += contacts.filter { have.contains($0.contact.email) }.map { "\($0.contact.email) is already in this bulk mail." }
        let room = ContactList.limit - have.count
        let fresh = contacts.filter { !have.contains($0.contact.email) }
        if fresh.count > room { problems.append("Only \(max(room, 0)) more fit: a bulk mail holds up to \(ContactList.limit) people.") }
        let rows = fresh.prefix(max(room, 0)).map { item in
            let c = item.contact
            return MailRecipient(campaignID: campaign.id, email: c.email, name: c.name, fields: c.fields,
                                 flags: (ContactList.isRole(c.email) ? ["role"] : []) + (recent.contains(c.email) ? ["mailed_recently"] : []), rowID: item.rowID)
        }
        guard !rows.isEmpty else { return problems }
        do {
            try await server.add(Array(rows))
            bulkRecipients[campaign.id, default: []] += rows
        } catch {
            problems.insert(serverBehind ? "Update your server (Settings › Server) to use Bulk Mail." : "Couldn't add all the contacts. Check your connection and try again.", at: 0)
            await loadRecipients(campaign) // some may have been saved before the failure: show what's really there
        }
        return problems
    }

    /// The AI writes these contacts' mails on the server, 10 at a time, with the owner's style `note` if given.
    func writeMails(_ ids: [String], in campaign: MailCampaign, note: String = "") async {
        guard let server, bulkWorking == nil, !ids.isEmpty else { return }
        defer { bulkWorking = nil }
        for start in stride(from: 0, to: ids.count, by: 10) {
            bulkWorking = ids.count > 10 ? "Writing \(start + 1)–\(min(start + 10, ids.count)) of \(ids.count)…" : "Writing…"
            do { try await server.writeBulk(campaign.id, ids: Array(ids[start..<min(start + 10, ids.count)]), note: note) } catch {
                saveProblem = error.localizedDescription
                break
            }
            await loadRecipients(campaign)
        }
        if campaign.status == .draft { await setStatus(.review, of: campaign, onlyFrom: [.draft]) }
    }

    /// The owner's edit, approval or skip of one mail: shown at once, put back if the save fails.
    func update(_ recipient: MailRecipient) async {
        guard let server, let i = bulkRecipients[recipient.campaignID]?.firstIndex(where: { $0.id == recipient.id }) else { return }
        let before = bulkRecipients[recipient.campaignID]?[i]
        guard before != recipient else { return }
        bulkRecipients[recipient.campaignID]?[i] = recipient
        do { try await server.save(recipient) } catch {
            if let before, let j = bulkRecipients[recipient.campaignID]?.firstIndex(where: { $0.id == recipient.id }) { bulkRecipients[recipient.campaignID]?[j] = before }
            saveProblem = "Couldn't save that mail. Check your connection."
        }
    }

    /// Takes someone out of the bulk mail; with `forever`, they also go on the do-not-mail list.
    func remove(_ recipient: MailRecipient, forever: Bool = false) async {
        guard let server else { return }
        // A mail that went out stays on record (it counts toward the daily limit); while a batch sends, take mails out instead.
        let sending = [.sending, .paused].contains(campaigns.first { $0.id == recipient.campaignID }?.status)
        guard ![.sent, .failed, .bounced, .replied, .inDrafts].contains(recipient.status), !(sending && recipient.status == .approved) else {
            saveProblem = sending ? "This bulk mail is sending. Use Don't Send This One, or pause it first." : "That mail already went out, so it stays on record."
            return
        }
        do {
            if forever { try await server.blockAddress(recipient.email) }
            try await server.delete(recipient)
        } catch {
            saveProblem = "Couldn't remove \(recipient.email). Check your connection."
            return
        }
        bulkRecipients[recipient.campaignID]?.removeAll { $0.id == recipient.id }
        offerUndo("Removed \(recipient.name.isEmpty ? recipient.email : recipient.name)") { [weak self] in
            guard let self, let server = self.server else { return }
            if forever { try? await server.unblockAddress(recipient.email) }
            // Back as written, never approved: an Undo must not quietly put someone back into a batch.
            var back = recipient
            if back.status == .approved { back.status = .written }
            do { try await server.add([back]); self.bulkRecipients[recipient.campaignID, default: []].append(back) } catch {
                self.saveProblem = "Couldn't bring \(recipient.email) back."
            }
        }
    }

    /// Every approved mail into the account's Drafts folder, where Apple Mail can send it (step 1 of ADR-0003). The server
    /// does a batch per call (smaller with attachments), so this asks until none are left.
    func saveBulkDrafts(_ campaign: MailCampaign) async {
        guard let server, bulkWorking == nil else { return }
        bulkWorking = "Saving to Drafts…"
        defer { bulkWorking = nil }
        var total = 0
        do {
            while true {
                let (saved, left) = try await server.saveBulkDrafts(campaign.id)
                total += saved
                await loadRecipients(campaign)
                if saved == 0 || left == 0 { break }
                bulkWorking = "Saving to Drafts… \(total) done, \(left) to go"
            }
        } catch {
            saveProblem = error.localizedDescription
        }
        if total > 0 { announce(total == 1 ? "1 mail is in Drafts, ready to send from Apple Mail." : "\(total) mails are in Drafts, ready to send from Apple Mail.") }
    }

    /// Sends a bulk mail's approved mails after one Touch ID: the server then sends them slowly, within the daily limit,
    /// and pauses itself if the mail provider objects (ADR-0003 §3). Returns a problem to show, or nil.
    func sendBulk(_ campaign: MailCampaign, dailyLimit: Int) async -> String? {
        guard let server else { return "Sign in first." }
        let mails = (bulkRecipients[campaign.id] ?? []).filter { $0.status == .approved && !$0.body.isEmpty }
        guard !mails.isEmpty else { return "Approve some mails first." }
        // shortcut: the whole batch goes in one request; 500 normal mails (~1 KB each) fit easily, very long ones may not.
        guard mails.count <= 500 else { return "Up to 500 mails per batch. Send these, then the rest." }
        var changed = campaigns.first { $0.id == campaign.id } ?? campaign
        changed.dailyLimit = min(max(dailyLimit, 1), 100)
        await update(changed)
        do {
            let action = try await server.proposeBulkSend(changed, mails: mails)
            do { try await server.approveRed(action) } catch {
                try? await server.setStatus("declined", for: action) // no half-approved batch left behind
                if let problem = error as? ApprovalKey.Problem { return problem.message }
                return "Couldn't approve the batch. Check your connection and try again."
            }
            await setStatus(.sending, of: changed)
            return nil
        } catch {
            return serverBehind ? "Update your server (Settings › Server) to send bulk mail." : "Couldn't start sending. Check your connection and try again."
        }
    }

    /// Approves all these written mails in one go (for a big batch nobody reads one by one).
    func approveAll(_ people: [MailRecipient], in campaign: MailCampaign) async {
        guard let server, !people.isEmpty else { return }
        do { try await server.approve(people.map(\.id)) } catch {
            saveProblem = "Couldn't approve them. Check your connection and try again."
        }
        await loadRecipients(campaign)
    }

    /// Takes one mail out of a sending batch, unless the server has already sent it.
    func takeOut(_ recipient: MailRecipient) async {
        guard let server, let campaign = campaigns.first(where: { $0.id == recipient.campaignID }) else { return }
        do {
            if try await !server.takeOut(recipient) { saveProblem = "That mail had already gone out." }
        } catch {
            saveProblem = "Couldn't take that mail out. Check your connection."
        }
        await loadRecipients(campaign)
    }

    /// Pause stops the next mail from going out; Resume carries on where it stopped.
    func setSending(_ on: Bool, for campaign: MailCampaign) async {
        // Conditional: Resume only a paused batch, Pause only a sending one, so a "done" from the server is never undone.
        await setStatus(on ? .sending : .paused, of: campaign, onlyFrom: [on ? .paused : .sending])
    }

    /// A bulk mail's status changes only here, never through ordinary edits: the server also changes it (paused by a
    /// provider limit, done when the batch is through), so a stale copy in the app must never write it back.
    private func setStatus(_ status: MailCampaign.Status, of campaign: MailCampaign, onlyFrom: [MailCampaign.Status]? = nil) async {
        guard let server else { return }
        do {
            let changed = try await server.setStatus(status, of: campaign.id, onlyFrom: onlyFrom)
            if !changed { saveProblem = "That bulk mail changed in the meantime. Here's where it is now." }
        } catch {
            saveProblem = "Couldn't update the bulk mail. Check your connection."
        }
        await loadCampaigns()
    }

    /// Files for every mail of a bulk mail (a portfolio deck, pictures), checked against the server's limits first.
    func attach(_ files: [URL], to campaign: MailCampaign) async {
        guard let server, var changed = campaigns.first(where: { $0.id == campaign.id }) else { return }
        // Sizes first: nothing is read until every file is known to fit.
        let sizes = files.map { file -> (name: String, size: Int) in
            let access = file.startAccessingSecurityScopedResource()
            defer { if access { file.stopAccessingSecurityScopedResource() } }
            return (file.lastPathComponent, (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        if let problem = MailAttachment.problem(adding: sizes, to: changed.attachments) {
            saveProblem = problem
            return
        }
        let read = files.compactMap { file -> (name: String, data: Data)? in
            let access = file.startAccessingSecurityScopedResource()
            defer { if access { file.stopAccessingSecurityScopedResource() } }
            return (try? Data(contentsOf: file)).map { (file.lastPathComponent, $0) }
        }
        bulkWorking = "Attaching…"
        defer { bulkWorking = nil }
        for file in read {
            guard let type = MailAttachment.types[(file.name as NSString).pathExtension.lowercased()] else { continue }
            do { changed.attachments.append(try await server.uploadFile(file.data, name: file.name, type: type, folder: campaign.id)) } catch {
                saveProblem = serverBehind ? "Update your server (Settings › Server) to attach files." : "Couldn't attach “\(file.name)”. Check your connection."
                break
            }
        }
        await update(changed)
    }

    func removeAttachment(_ file: MailAttachment, from campaign: MailCampaign) async {
        guard let server, var changed = campaigns.first(where: { $0.id == campaign.id }) else { return }
        changed.attachments.removeAll { $0 == file }
        await update(changed)
        // A file from a Space stays: the Space still shows it. Only one uploaded to this bulk mail is deleted.
        if file.path.split(separator: "/").dropFirst().first.map(String.init) == campaign.id { try? await server.deleteFile(file.path) }
    }

    // MARK: Space pages (Page mode, ADR-0002)

    /// Each Space's page blocks, in order.
    private(set) var spaceBlocks: [String: [SpaceBlock]] = [:]

    func loadBlocks(_ space: Space) async {
        guard let server, email != nil, let blocks = try? await server.blocks(of: space.id) else { return }
        spaceBlocks[space.id] = blocks
    }

    /// A new block after `after` (or at the end), saved behind; returns it so the page can focus it.
    @discardableResult
    func addBlock(_ kind: SpaceBlock.Kind, in space: Space, after: SpaceBlock? = nil, data: SpaceBlock.Data = .init()) async -> SpaceBlock {
        let blocks = spaceBlocks[space.id] ?? []
        let next = after.flatMap { a in blocks.first { $0.position > a.position } }
        let position = SpaceBlock.position(between: after?.position ?? blocks.last?.position, and: after == nil ? nil : next?.position)
        let block = SpaceBlock(spaceID: space.id, position: position, kind: kind, data: data)
        spaceBlocks[space.id] = (blocks + [block]).sorted { $0.position < $1.position }
        // A block the server didn't take mustn't stay on the page as if it were kept.
        if await !saveBlock(block) { spaceBlocks[space.id]?.removeAll { $0.id == block.id } }
        return block
    }

    /// A block's text, link, minutes or picture changed: shown at once, saved behind.
    func update(_ block: SpaceBlock) async {
        guard let i = spaceBlocks[block.spaceID]?.firstIndex(where: { $0.id == block.id }), spaceBlocks[block.spaceID]?[i] != block else { return }
        spaceBlocks[block.spaceID]?[i] = block
        await saveBlock(block)
    }

    /// Up or down one place on the page.
    func move(_ block: SpaceBlock, by step: Int) async {
        guard var blocks = spaceBlocks[block.spaceID], let i = blocks.firstIndex(where: { $0.id == block.id }) else { return }
        let j = i + step
        guard blocks.indices.contains(j) else { return }
        blocks.swapAt(i, j)
        (blocks[i].position, blocks[j].position) = (blocks[j].position, blocks[i].position)
        spaceBlocks[block.spaceID] = blocks.sorted { $0.position < $1.position }
        await saveBlock(blocks[i])
        await saveBlock(blocks[j])
    }

    func delete(_ block: SpaceBlock) async {
        guard let server else { return }
        do { try await server.delete(block) } catch {
            saveProblem = "Couldn't delete that block. Check your connection and try again."
            return
        }
        spaceBlocks[block.spaceID]?.removeAll { $0.id == block.id }
        await removeCanvasCards(pointingAt: block.id, in: block.spaceID)
        // A table's rows go with it on the server (cascade), so Undo puts them back too.
        let rows = tableRows.removeValue(forKey: block.id) ?? []
        offerUndo("Deleted \(block.kind.title.lowercased())") { [weak self] in
            guard let self else { return }
            self.spaceBlocks[block.spaceID] = ((self.spaceBlocks[block.spaceID] ?? []) + [block]).sorted { $0.position < $1.position }
            guard await self.saveBlock(block), !rows.isEmpty else { return }
            do { try await server.add(rows); self.tableRows[block.id] = rows } catch { self.saveProblem = "The table is back, but its rows couldn't be restored." }
        }
    }

    @discardableResult
    private func saveBlock(_ block: SpaceBlock) async -> Bool {
        guard let server else { return false }
        do { try await server.save(block); return true } catch {
            saveProblem = serverBehind ? "Update your server (Settings › Server) to use Page mode." : "Couldn't save the page. Check your connection."
            return false
        }
    }

    // MARK: Space tables and files

    /// Each table block's rows, in order.
    private(set) var tableRows: [String: [SpaceRow]] = [:]
    /// Rows that went out in a bulk mail → the mail's latest status, shown as a column in the table.
    private(set) var rowMailStatus: [String: MailRecipient.Status] = [:]

    /// Tables from every Space, read on each sync, so their dated cards reach Today, Calendar and the notch without
    /// opening the Space.
    private(set) var allTables: [SpaceBlock] = []

    func loadCards() async {
        guard let server, let tables = try? await server.tableBlocks() else { return }
        allTables = tables
        let dated = tables.filter { $0.data.columns?.contains { $0.kind == .date } == true }.map(\.id)
        guard let rows = try? await server.rows(in: dated) else { return }
        let grouped = Dictionary(grouping: rows, by: \.blockID)
        // A Space loaded on screen keeps its own rows (they may hold an edit still saving); the rest take the server's.
        for table in tables where tableRows[table.id] == nil || spaceBlocks[table.spaceID] == nil {
            if dated.contains(table.id) { tableRows[table.id] = grouped[table.id] ?? [] }
        }
    }

    /// Every table as it is now: an open Space's own copy (newest, and without the ones deleted there), else the
    /// synced one; tables of deleted Spaces drop out.
    var liveTables: [SpaceBlock] {
        let live = Set(spaces.map(\.id))
        var tables = allTables.filter { live.contains($0.spaceID) && spaceBlocks[$0.spaceID] == nil }
        for (spaceID, blocks) in spaceBlocks where live.contains(spaceID) { tables += blocks.filter { $0.kind == .table } }
        return tables
    }

    /// Cards not done yet with a date, soonest first.
    var datedCards: [DatedCard] {
        liveTables.flatMap { SpaceTable.datedCards($0, rows: tableRows[$0.id] ?? []) }.sorted { $0.due < $1.due }
    }

    /// Ticks a card off from Today, Calendar or the notch: its Status goes to Done (or its Done box is ticked), with Undo.
    /// A repeating card moves on to its next date instead.
    func completeCard(_ rowID: String) async {
        guard let card = datedCards.first(where: { $0.rowID == rowID }), let table = liveTables.first(where: { $0.id == card.blockID }),
              let row = tableRows[card.blockID]?.first(where: { $0.id == rowID }) else { return }
        if let rule = row.cells[SpaceTable.repeatKey].flatMap(SpaceTable.Repeat.init),
           let date = table.data.columns?.first(where: { $0.kind == .date }),
           let next = SpaceTable.next(after: row.cells[date.id] ?? "", repeat: rule) {
            var changed = row
            changed.cells[date.id] = next
            guard await update(changed) else { return }
            playFinishSound()
            let day = SpaceTable.when(next).map { $0.date.formatted(.dateTime.weekday(.wide)) } ?? "next time"
            offerUndo("Done, back \(day): \(card.title)") { [weak self] in
                guard let self, var now = self.tableRows[row.blockID]?.first(where: { $0.id == rowID }),
                      now.cells[date.id] == next else { return } // moved again since: leave it
                now.cells[date.id] = row.cells[date.id]
                await self.update(now)
            }
            return
        }
        guard let done = SpaceTable.doneCell(columns: table.data.columns ?? []) else {
            saveProblem = "“\(card.title)” has nothing to mark it done. Add a Done option to its Status, or a Done checkbox."
            return
        }
        var changed = row
        changed.cells[done.column] = done.value
        guard await update(changed) else { return }
        playFinishSound()
        offerUndo("Done: \(card.title)") { [weak self] in
            guard let self, var now = self.tableRows[row.blockID]?.first(where: { $0.id == rowID }) else { return }
            now.cells[done.column] = row.cells[done.column]
            await self.update(now)
        }
    }

    /// Later, for a card: a new day and time in its Date, with Undo.
    private func moveCard(_ rowID: String, to date: Date, label: String) async {
        guard let card = datedCards.first(where: { $0.rowID == rowID }), let table = liveTables.first(where: { $0.id == card.blockID }),
              let column = table.data.columns?.first(where: { $0.kind == .date }),
              var row = tableRows[card.blockID]?.first(where: { $0.id == rowID }) else { return }
        let before = row.cells[column.id]
        row.cells[column.id] = SpaceTable.dateCell(date, timed: true)
        guard await update(row) else { return }
        offerUndo("Moved to \(label): \(card.title)") { [weak self] in
            guard let self, var now = self.tableRows[card.blockID]?.first(where: { $0.id == rowID }) else { return }
            now.cells[column.id] = before
            await self.update(now)
        }
    }

    func loadRows(_ block: SpaceBlock) async {
        guard let server, let rows = try? await server.rows(of: block.id) else { return }
        tableRows[block.id] = rows
        rowMailStatus.merge(await server.mailStatus(of: rows.map(\.id))) { $1 }
    }

    func addRow(to block: SpaceBlock) async {
        guard let server else { return }
        let rows = tableRows[block.id] ?? []
        guard rows.count < SpaceTable.rowLimit else { saveProblem = "A table holds up to \(SpaceTable.rowLimit) rows."; return }
        let row = SpaceRow(blockID: block.id, position: SpaceBlock.position(between: rows.last?.position, and: nil))
        tableRows[block.id] = rows + [row]
        do { try await server.save(row) } catch {
            tableRows[block.id]?.removeAll { $0.id == row.id }
            saveProblem = serverBehind ? "Update your server (Settings › Server) to use tables." : "Couldn't add a row. Check your connection."
        }
    }

    /// A cell changed: shown at once, put back if the save fails. False when nothing was saved.
    @discardableResult
    func update(_ row: SpaceRow) async -> Bool {
        guard let server, let i = tableRows[row.blockID]?.firstIndex(where: { $0.id == row.id }), let before = tableRows[row.blockID]?[i], before != row else { return false }
        tableRows[row.blockID]?[i] = row
        do { try await server.save(row); return true } catch {
            if let j = tableRows[row.blockID]?.firstIndex(where: { $0.id == row.id }) { tableRows[row.blockID]?[j] = before }
            saveProblem = "Couldn't save that cell. Check your connection."
            return false
        }
    }

    func delete(_ row: SpaceRow) async {
        guard let server else { return }
        do { try await server.delete(row) } catch {
            saveProblem = "Couldn't delete that row. Check your connection."
            return
        }
        tableRows[row.blockID]?.removeAll { $0.id == row.id }
        if let spaceID = spaceBlocks.first(where: { $0.value.contains { $0.id == row.blockID } })?.key {
            await removeCanvasCards(pointingAt: row.id, in: spaceID)
        }
        offerUndo("Deleted a row") { [weak self] in
            guard let self, let server = self.server else { return }
            self.tableRows[row.blockID] = ((self.tableRows[row.blockID] ?? []) + [row]).sorted { $0.position < $1.position }
            do { try await server.save(row) } catch {
                self.tableRows[row.blockID]?.removeAll { $0.id == row.id }
                self.saveProblem = "Couldn't bring that row back. Check your connection."
            }
        }
    }

    func setColumns(_ columns: [SpaceColumn], of block: SpaceBlock) async {
        var changed = spaceBlocks[block.spaceID]?.first { $0.id == block.id } ?? block
        changed.data.columns = Array(columns.prefix(SpaceTable.columnLimit))
        await update(changed)
    }

    /// A property's new type, with its cells rewritten to match (see SpaceTable.converting): cells first, so a card never
    /// shows an option id as text.
    func changeKind(of column: SpaceColumn, to kind: SpaceColumn.Kind, in block: SpaceBlock) async {
        guard let server else { return }
        let current = spaceBlocks[block.spaceID]?.first { $0.id == block.id } ?? block
        let (changed, rows, dropped) = SpaceTable.converting(column, to: kind, rows: tableRows[block.id] ?? [])
        if !rows.isEmpty {
            let byID = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, $0) })
            tableRows[block.id] = tableRows[block.id]?.map { byID[$0.id] ?? $0 }
            do { try await server.save(rows) } catch {
                saveProblem = "Couldn't change the type. Check your connection."
                await loadRows(current)
                return
            }
        }
        await setColumns((current.data.columns ?? []).map { $0.id == column.id ? changed : $0 }, of: current)
        if dropped > 0 { announce("Only the first 30 values became options; \(dropped) more stay as text. Switch back to Text to see them.") }
    }

    /// A request from the page's AI bar for one table: open its AI preview with this ask, or (`paste`) turn this text
    /// into rows. The table that matches `blockID` picks it up.
    struct TableAIRequest: Equatable {
        enum Kind { case change, paste, ideas }
        let id = UUID()
        let blockID: String
        let text: String
        let kind: Kind
    }

    /// "Spread over the week" on a table: its open cards without a date go onto the next five working days, evenly
    /// (see SpaceTable.spread), saved together, with Undo. Nothing goes to the AI.
    func spreadOverWeek(_ block: SpaceBlock) async {
        guard let server else { return }
        let current = spaceBlocks[block.spaceID]?.first { $0.id == block.id } ?? block
        let columns = current.data.columns ?? []
        guard columns.contains(where: { $0.kind == .date }) else { announce("Add a Date property to this table first.", failed: true); return }
        let before = tableRows[block.id] ?? []
        let changed = SpaceTable.spread(before, columns: columns)
        guard !changed.isEmpty else { announce("Every open card already has a date.", failed: true); return }
        let byID = Dictionary(uniqueKeysWithValues: changed.map { ($0.id, $0) })
        tableRows[block.id] = before.map { byID[$0.id] ?? $0 }
        do { try await server.save(changed) } catch {
            // Saved in batches, so some may have gone through: show what the server has.
            saveProblem = "Couldn't save the dates. Check your connection."
            await loadRows(current)
            return
        }
        let dateID = columns.first { $0.kind == .date }!.id
        offerUndo("Spread \(changed.count) \(changed.count == 1 ? "card" : "cards") over the week") { [weak self] in
            guard let self, let server = self.server else { return }
            // Only the dates it set go back: a card moved to another day since, or anything else edited, stays.
            let back = (self.tableRows[block.id] ?? []).filter { row in
                byID[row.id].map { $0.cells[dateID] == row.cells[dateID] } == true
            }.map { row in
                var row = row
                row.cells[dateID] = nil
                return row
            }
            let undone = Dictionary(uniqueKeysWithValues: back.map { ($0.id, $0) })
            self.tableRows[block.id] = self.tableRows[block.id]?.map { undone[$0.id] ?? $0 }
            do { try await server.save(back) } catch {
                self.saveProblem = "Couldn't put the dates back. Check your connection."
                await self.loadRows(current)
            }
        }
    }
    var tableAIRequest: TableAIRequest?

    /// Many new rows at once (pasted text the AI turned into rows), saved in one go.
    func addRows(_ cells: [[String: String]], to block: SpaceBlock) async -> Bool {
        guard let server, !cells.isEmpty else { return false }
        let existing = tableRows[block.id] ?? []
        let room = SpaceTable.rowLimit - existing.count
        var position = existing.last?.position ?? 0
        let rows = cells.prefix(max(room, 0)).map { cells -> SpaceRow in
            position += 1
            return SpaceRow(blockID: block.id, position: position, cells: cells)
        }
        do {
            try await server.add(rows)
            tableRows[block.id] = existing + rows
            return true
        } catch {
            saveProblem = "Couldn't add the rows. Check your connection and try again."
            await loadRows(block)
            return false
        }
    }

    /// "/card Leads: Call Ana friday 3pm" from the notch: the name goes in the table's first Text property and the date
    /// in its first Date one (so a timed card reminds in the notch), with Undo. Without "Table:", a table whose name
    /// starts the text is used ("Leads call Ana"). Returns a problem to show, or nil.
    func addCard(_ text: String, due: Date?, timed: Bool, table name: String?) async -> String? {
        let label = { (t: SpaceBlock) in (t.data.text ?? "").trimmingCharacters(in: .whitespaces) }
        let tables = liveTables.filter { !label($0).isEmpty }
        let match: (table: SpaceBlock, title: String)? = if let name {
            tables.first { label($0).caseInsensitiveCompare(name) == .orderedSame }.map { ($0, text) }
        } else {
            tables.filter { text.lowercased().hasPrefix(label($0).lowercased() + " ") }
                .max { label($0).count < label($1).count }
                .map { ($0, String(text.dropFirst(label($0).count)).trimmingCharacters(in: .whitespaces)) }
        }
        guard let (table, title) = match else {
            let names = tables.prefix(3).map { "“\(label($0))”" }.formatted()
            return tables.isEmpty ? "Add a table to a Space first." : "No table called that. Try /card \(label(tables[0])): \(text)" + (tables.count > 1 ? " (tables: \(names))" : "")
        }
        let columns = table.data.columns ?? []
        guard let name = columns.first(where: { $0.kind == .text }) else { return "“\(label(table))” has no Text property for the card's name." }
        var cells = [name.id: String(title.prefix(SpaceTable.cellLimit))]
        if let due, let date = columns.first(where: { $0.kind == .date }) { cells[date.id] = SpaceTable.dateCell(due, timed: timed) }
        if tableRows[table.id] == nil { await loadRows(table) } // new cards go after the ones already there
        guard let rows = tableRows[table.id] else { return "Couldn't open “\(label(table))”. Check your connection." }
        guard rows.count < SpaceTable.rowLimit else { return "A table holds up to \(SpaceTable.rowLimit) rows." }
        guard await addRows([cells], to: table), let row = tableRows[table.id]?.last else { return saveProblem }
        let at = due.map { " · " + $0.formatted(timed ? .dateTime.weekday(.abbreviated).day().hour().minute() : .dateTime.weekday(.abbreviated).day()) } ?? ""
        offerUndo("Card added to \(label(table)): \(title)\(at)") { [weak self] in
            guard let self, let server = self.server else { return }
            do {
                try await server.delete(row)
                self.tableRows[table.id]?.removeAll { $0.id == row.id }
            } catch { self.saveProblem = "Couldn't remove that card. Check your connection." }
        }
        return nil
    }

    /// A CSV into a table: its header names match columns by name (new names become new columns), its lines become rows.
    func importCSV(_ text: String, into block: SpaceBlock) async {
        guard let server else { return }
        let (incoming, values) = SpaceTable.fromCSV(text)
        guard !incoming.isEmpty, !values.isEmpty else { saveProblem = "That file has no rows under a header line."; return }
        var columns = spaceBlocks[block.spaceID]?.first { $0.id == block.id }?.data.columns ?? []
        var map: [String: String] = [:] // incoming column id → table column id
        for column in incoming {
            if let same = columns.first(where: { $0.name.caseInsensitiveCompare(column.name) == .orderedSame }) { map[column.id] = same.id }
            else if columns.count < SpaceTable.columnLimit { columns.append(column); map[column.id] = column.id }
        }
        await setColumns(columns, of: block)
        let existing = tableRows[block.id] ?? []
        let room = SpaceTable.rowLimit - existing.count
        var position = existing.last?.position ?? 0
        let rows = values.prefix(max(room, 0)).map { cells -> SpaceRow in
            position += 1
            return SpaceRow(blockID: block.id, position: position,
                            cells: Dictionary(cells.compactMap { key, value in map[key].map { ($0, value) } }, uniquingKeysWith: { a, _ in a }))
        }
        do {
            try await server.add(rows)
            tableRows[block.id] = existing + rows
            if values.count > room { saveProblem = "Only the first \(max(room, 0)) rows fit: a table holds up to \(SpaceTable.rowLimit)." }
        } catch {
            saveProblem = serverBehind ? "Update your server (Settings › Server) to use tables." : "Couldn't import the rows. Check your connection."
        }
    }

    /// A document or picture into a Space as a file block. Its text is read here on the Mac (PDF, Word), so the Space
    /// knows what it says without any AI call.
    func addFile(_ file: URL, to space: Space, into empty: SpaceBlock? = nil) async {
        guard let server else { return }
        let access = file.startAccessingSecurityScopedResource()
        defer { if access { file.stopAccessingSecurityScopedResource() } }
        let name = file.lastPathComponent
        let size = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        if let problem = MailAttachment.problem(adding: [(name, size)], to: []) { saveProblem = problem; return }
        guard let type = MailAttachment.types[(name as NSString).pathExtension.lowercased()],
              let data = await Task.detached(operation: { try? Data(contentsOf: file) }).value else {
            saveProblem = "Couldn't read “\(name)”."
            return
        }
        let text = await Task.detached { Self.fileText(data, type: type) }.value
        do {
            let stored = try await server.uploadFile(data, name: name, type: type, folder: space.id)
            var info = SpaceBlock.Data(text: String(name.prefix(200)), ref: stored.path)
            (info.body, info.size, info.type) = (text, data.count, type)
            if var block = empty { block.data = info; await update(block) } else { await addBlock(.file, in: space, data: info) }
        } catch {
            saveProblem = serverBehind ? "Update your server (Settings › Server) to add files." : "Couldn't upload “\(name)”. Check your connection."
        }
    }

    /// A file into a table's File cell: same kinds and sizes as a Space's files, kept in the owner's folder.
    func attachFile(_ file: URL, to row: SpaceRow, column: String) async {
        guard let server else { return }
        let access = file.startAccessingSecurityScopedResource()
        defer { if access { file.stopAccessingSecurityScopedResource() } }
        let name = file.lastPathComponent
        let size = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        if let problem = MailAttachment.problem(adding: [(name, size)], to: []) { saveProblem = problem; return }
        guard let type = MailAttachment.types[(name as NSString).pathExtension.lowercased()],
              let data = await Task.detached(operation: { try? Data(contentsOf: file) }).value else {
            saveProblem = "Couldn't read “\(name)”."
            return
        }
        do {
            let stored = try await server.uploadFile(data, name: name, type: type, folder: row.blockID)
            guard var changed = tableRows[row.blockID]?.first(where: { $0.id == row.id }) else {
                try? await server.deleteFile(stored.path) // the card went while uploading
                return
            }
            let old = changed.cells[column].flatMap { SpaceTable.fileParts($0) }
            changed.cells[column] = SpaceTable.fileCell(path: stored.path, name: name)
            await update(changed)
            if let old { await deleteUnused(old.path, in: row.blockID) }
        } catch {
            saveProblem = serverBehind ? "Update your server (Settings › Server) to add files." : "Couldn't upload “\(name)”. Check your connection."
        }
    }

    /// Takes a file out of a File cell and deletes it from the owner's folder.
    // shortcut: deleting a whole card or table leaves its files in the folder; add a cleanup when storage use matters.
    func removeFile(from row: SpaceRow, column: String) async {
        guard var changed = tableRows[row.blockID]?.first(where: { $0.id == row.id }),
              let file = changed.cells[column].flatMap({ SpaceTable.fileParts($0) }) else { return }
        changed.cells[column] = nil
        await update(changed)
        await deleteUnused(file.path, in: row.blockID)
    }

    /// Deletes a stored file unless another card still holds it (a duplicated card shares its file).
    private func deleteUnused(_ path: String, in blockID: String) async {
        let held = (tableRows[blockID] ?? []).contains { row in row.cells.values.contains { SpaceTable.fileParts($0)?.path == path } }
        if !held { try? await server?.deleteFile(path) }
    }

    /// Downloads one of the owner's files and opens it in its usual app (Preview, Keynote, Word).
    func openFile(_ path: String, name: String) async {
        #if os(macOS)
        guard let server else { return }
        do {
            let data = try await server.file(path)
            let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appending(path: (name as NSString).lastPathComponent.replacingOccurrences(of: "/", with: "-"))
            try data.write(to: url)
            NSWorkspace.shared.open(url)
        } catch {
            saveProblem = "Couldn't open “\(name)”. Check your connection and try again."
        }
        #endif
    }

    /// The start of a PDF's or Word file's text, at most ~15 KB (a block's data is capped at 20 KB); nil for others.
    nonisolated static func fileText(_ data: Data, type: String) -> String? {
        #if os(macOS)
        var text: String?
        if type == "application/pdf" { text = PDFDocument(data: data)?.string }
        else if type.hasSuffix("wordprocessingml.document") {
            text = try? NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.officeOpenXML], documentAttributes: nil).string
        }
        guard var clean = text?.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces), !clean.isEmpty else { return nil }
        while clean.utf8.count > 15_000 { clean = String(clean.prefix(clean.count * 9 / 10)) }
        return clean
        #else
        return nil
        #endif
    }

    /// What a Space says, for a bulk mail's "What it's about": its goal, its page's headings and text, its notes and
    /// the start of its files. The owner edits it before anything is written.
    func spaceContext(_ space: Space) -> String {
        var parts = space.goal.isEmpty ? [] : ["Goal: \(space.goal)"]
        for block in spaceBlocks[space.id] ?? [] {
            switch block.kind {
            case .heading, .text: if let text = block.data.text, !text.isEmpty { parts.append(text) }
            case .file: if let body = block.data.body { parts.append("From \(block.data.text ?? "a file"): \(body.prefix(1500))") }
            default: break
            }
        }
        for note in notes.filter({ $0.spaceID == space.id }).prefix(5) { parts.append("Note \(note.title): \(note.body.prefix(400))") }
        return String(parts.joined(separator: "\n\n").prefix(8000))
    }

    /// The Space's files that can go with a mail.
    func spaceFiles(_ spaceID: String) -> [MailAttachment] {
        (spaceBlocks[spaceID] ?? []).compactMap { b in
            guard b.kind == .file, let path = b.data.ref, let type = b.data.type else { return nil }
            return MailAttachment(path: path, name: b.data.text ?? "File", type: type, size: b.data.size ?? 0)
        }
    }

    /// One of the Space's files onto every mail of a bulk mail, without uploading it again.
    func attachExisting(_ file: MailAttachment, to campaign: MailCampaign) async {
        guard var changed = campaigns.first(where: { $0.id == campaign.id }), !changed.attachments.contains(file) else { return }
        if let problem = MailAttachment.problem(adding: [(file.name, file.size)], to: changed.attachments) { saveProblem = problem; return }
        changed.attachments.append(file)
        await update(changed)
    }

    /// A picture for a page block: made small, stored on the owner's server; returns its path.
    func uploadBlockImage(from file: URL, in space: Space) async -> String? {
        #if os(macOS)
        guard let server else { return nil }
        let access = file.startAccessingSecurityScopedResource()
        defer { if access { file.stopAccessingSecurityScopedResource() } }
        let bytes = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        let ready = bytes > 60_000_000 ? nil : await Task.detached(operation: { (try? Data(contentsOf: file)).flatMap { CanvasImage.jpeg(from: $0) } }).value
        guard let ready else {
            saveProblem = bytes > 60_000_000 ? "That picture is too big. Pictures up to 60 MB work." : "That file isn't a picture Blink can read."
            return nil
        }
        guard let path = try? await server.uploadCanvasImage(ready.data, space: space.id) else {
            saveProblem = "Couldn't upload the picture. Check your connection and try again."
            return nil
        }
        canvasImages[path] = NSImage(data: ready.data)
        return path
        #else
        return nil
        #endif
    }

    /// A heading's text or a section's title, edited in place.
    func relabel(_ node: SpaceNode, to label: String) {
        // 200 as the database counts (code points), so a title of emoji can't pass here and fail there.
        let clean = label.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
        let text = String(String.UnicodeScalarView(clean.unicodeScalars.prefix(200)))
        change(node) { $0.label = text }
    }

    /// A new heading or section at `spot`, ready to name.
    func addMark(_ kind: SpaceNode.Kind, in space: Space, at spot: (x: Double, y: Double)) async -> SpaceNode {
        let place = CanvasLayout.onSheet(spot)
        let node = SpaceNode(spaceID: space.id, kind: kind, x: place.x, y: place.y, color: kind == .section ? space.color : "gray",
                             label: kind == .section ? "Section" : "Heading")
        canvasNodes[space.id, default: []].append(node)
        await canvasWrite { try await server?.save(node) }
        return node
    }

    /// A change to how a node looks: shown at once, saved behind.
    private func change(_ node: SpaceNode, _ edit: (inout SpaceNode) -> Void) {
        guard var nodes = canvasNodes[node.spaceID], let i = nodes.firstIndex(where: { $0.id == node.id }) else { return }
        edit(&nodes[i])
        canvasNodes[node.spaceID] = nodes
        let changed = nodes[i]
        Task { await canvasWrite { try await server?.save(changed) } }
    }

    #if os(macOS)
    /// Pictures already fetched for the canvas, by their path on the server.
    private(set) var canvasImages: [String: NSImage] = [:]

    func loadCanvasImage(_ path: String) async {
        guard canvasImages[path] == nil, let server else { return }
        // shortcut: pictures stay in memory while Blink runs; cache them on disk if Spaces get heavy with images.
        if let data = try? await server.canvasImage(path), let image = NSImage(data: data) { canvasImages[path] = image }
    }

    /// A picture added to the canvas (from a file chosen or dropped): made small and stripped of its metadata, stored on the
    /// owner's server, and placed at `spot`.
    func addImage(from file: URL, in space: Space, at spot: (x: Double, y: Double)) async {
        guard let server else { return }
        let access = file.startAccessingSecurityScopedResource()
        defer { if access { file.stopAccessingSecurityScopedResource() } }
        // Huge files are refused before they're read; the picture is shrunk far below this anyway.
        let bytes = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        // Read and shrink off the main thread, so a drop of big photos doesn't freeze the window.
        let ready = bytes > 60_000_000 ? nil : await Task.detached(operation: { (try? Data(contentsOf: file)).flatMap { CanvasImage.jpeg(from: $0) } }).value
        guard let ready else {
            saveProblem = bytes > 60_000_000 ? "That picture is too big. Pictures up to 60 MB work." : "That file isn't a picture Blink can read."
            return
        }
        let path: String
        do { path = try await server.uploadCanvasImage(ready.data, space: space.id) } catch {
            saveProblem = "Couldn't upload the picture. Check your connection and try again."
            return
        }
        canvasImages[path] = NSImage(data: ready.data)
        let size = CanvasImage.size(width: ready.width, height: ready.height)
        let place = CanvasLayout.onSheet(spot)
        let node = SpaceNode(spaceID: space.id, kind: .image, ref: path, x: place.x, y: place.y, w: size.width, h: size.height)
        canvasNodes[space.id, default: []].append(node)
        await canvasWrite { try await server.save(node) }
    }
    #endif

    /// Takes a picture, heading or section off the canvas with its links, with Undo (a section's cards stay); a
    /// picture's file goes once Undo has passed.
    func removeNode(_ node: SpaceNode) async {
        guard let server else { return }
        let links = canvasEdges[node.spaceID]?.filter { $0.from == node.id || $0.to == node.id } ?? []
        do { try await server.delete(node) } catch {
            saveProblem = "Couldn't remove that. Check your connection and try again."
            return
        }
        canvasNodes[node.spaceID]?.removeAll { $0.id == node.id }
        canvasEdges[node.spaceID]?.removeAll { links.contains($0) }
        let what = switch node.kind { case .heading: "a heading"; case .section: "a section"; default: "a picture" }
        offerUndo("Removed \(what)") { [weak self] in
            guard let self else { return }
            canvasNodes[node.spaceID, default: []].append(node)
            canvasEdges[node.spaceID, default: []] += links
            await canvasWrite {
                try await server.save(node)
                for edge in links { try await server.save(edge) }
            }
        }
        guard node.kind == .image, let path = node.ref else { return }
        try? await Task.sleep(for: .seconds(Tokens.Hold.undoChip + 5))
        // A later action can keep the same Undo chip up longer; wait it out.
        while undoChip != nil || undoing { try? await Task.sleep(for: .seconds(1)) }
        guard canvasNodes[node.spaceID]?.contains(where: { $0.id == node.id }) != true else { return }
        // shortcut: a file whose removal fails (or Blink quits first) stays in the bucket unseen; sweep files with no node if storage grows.
        try? await server.removeCanvasImage(path)
    }

    func connect(_ from: SpaceNode, to: SpaceNode, in space: Space) async {
        guard from.id != to.id else { return }
        let edges = canvasEdges[space.id] ?? []
        guard !edges.contains(where: { ($0.from == from.id && $0.to == to.id) || ($0.from == to.id && $0.to == from.id) }) else { return }
        let edge = SpaceEdge(spaceID: space.id, from: from.id, to: to.id)
        canvasEdges[space.id] = edges + [edge]
        await canvasWrite { try await server?.save(edge) }
    }

    func disconnect(_ edge: SpaceEdge) async {
        canvasEdges[edge.spaceID]?.removeAll { $0.id == edge.id }
        await canvasWrite { try await server?.delete(edge) }
    }

    func complete(_ reminder: AgendaReminder, in space: Space) async {
        spaceReminders[space.id]?.removeAll { $0.id == reminder.id }
        await complete(reminder)
    }

    /// Deletes the space; its tasks and notes stay, outside any space.
    func deleteSpace(_ space: Space) async {
        guard let server, let index = spaces.firstIndex(where: { $0.id == space.id }) else { return }
        spaces.remove(at: index)
        do {
            try await server.delete(space)
            for i in items.indices where items[i].spaceID == space.id { items[i].spaceID = nil }
        } catch {
            spaces.insert(space, at: min(index, spaces.count))
            saveProblem = "Couldn't delete the space. Check your connection and try again."
        }
    }

    func move(_ item: BlinkItem, to spaceID: String?) async {
        var changed = item
        changed.spaceID = spaceID
        edit(changed)
        await save(item.id)
    }

    // MARK: Apple Reminders

    /// Ticks off a reminder. It leaves the list at once; the change reaches Apple Reminders straight after.
    func complete(_ reminder: AgendaReminder, offeringUndo: Bool = true) async {
        agenda.reminders.removeAll { $0.id == reminder.id }
        allReminders.removeAll { $0.id == reminder.id }
        playFinishSound()
        if offeringUndo { offerUndo("Done: \(reminder.title)") { [weak self] in await self?.reopen(reminder) } }
        await writeReminder { try await calendarReader.updateReminder(id: reminder.id, completed: true) }
    }

    func rename(_ reminder: AgendaReminder, to title: String) async {
        await writeReminder { try await calendarReader.updateReminder(id: reminder.id, title: title) }
    }

    func setDue(_ reminder: AgendaReminder, to due: Date?, reload: Bool = true) async {
        await writeReminder(reload: reload) { try await calendarReader.setReminderDue(id: reminder.id, due: due, timed: reminder.timed) }
    }

    @discardableResult
    private func writeReminder(reload: Bool = true, _ write: () async throws -> Void) async -> Bool {
        var worked = true
        do {
            try await write()
            saveProblem = nil
        } catch {
            saveProblem = "Couldn't change that reminder. It may have been deleted in Reminders."
            worked = false
        }
        if reload { await reloadAgenda() } // show what Reminders really holds now
        return worked
    }

    // MARK: Calendar

    /// Asked only when the user taps Connect Calendar, never at launch.
    func connectCalendar() async {
        let access = await calendarReader.requestAccess()
        // Load the agenda before saying "granted", so nothing shows "no meetings" while it loads.
        if access == .granted { await startCalendar() }
        calendarAccess = access
    }

    private func startCalendar() async {
        await reloadAgenda()
        guard !watchingCalendar else { return }
        watchingCalendar = true
        Task {
            for await _ in NotificationCenter.default.notifications(named: .EKEventStoreChanged) {
                await reloadAgenda()
            }
        }
    }

    /// Re-reads the calendar and uploads the snapshot when signed in.
    /// shortcut: reloads on launch, sign-in, check-in, calendar changes, wake and unlock; no midnight reload for a Mac left awake overnight; add one if reminders show stale.
    func reloadAgenda() async {
        guard calendarAccess == .granted || usesGoogleOnMac else { return }
        // One at a time: overlapping uploads could land out of order and bring back a deleted event.
        // Changes that arrive meanwhile get exactly one more pass.
        guard !reloading else { reloadAgain = true; return }
        reloading = true
        defer { reloading = false }
        repeat {
            reloadAgain = false
            let window = CalendarReader.window(from: .now)
            var read = calendarAccess == .granted ? await calendarReader.agenda(in: window) : .empty
            #if os(macOS)
            if let googleCalendar, googleAccount != nil {
                if let google = try? await googleCalendar.events(in: window) {
                    read = Agenda(events: GoogleCalendar.merge(read.events, google), reminders: read.reminders)
                }
                googleAccount = GoogleCalendar.email // nil once the user took Blink's access back in their Google account
            }
            #endif
            calendarEvents = read.events
            agenda = read
            showMeetings()
            allReminders = calendarAccess == .granted ? await calendarReader.openReminders() : [] // To-do shows every open reminder
            guard let server, email != nil, calendarAccess == .granted else { continue }
            // The device is the source of truth; a failed upload is simply retried by the next reload.
            try? await server.uploadCalendar(calendarEvents, window: window)
        } while reloadAgain
    }

    /// Marks a meeting done (left early, or finished): it leaves the notch and Today until the calendar drops it. Undo-able.
    /// Every timed meeting in `window` from this Mac's calendars, for the Calendar page's week and month.
    func events(in window: DateInterval) async -> [AgendaEvent] {
        guard calendarAccess == .granted else { return [] }
        return await calendarReader.agenda(in: window, allDay: true).events
    }

    func finishMeeting(_ event: AgendaEvent) {
        doneMeetings.insert(event.id)
        showMeetings()
        offerUndo("Meeting done: \(event.title)") { [weak self] in self?.reopenMeeting(event) }
    }

    /// Brings a meeting marked done back (Undo, or "Not done" on the Calendar page after a wrong tap).
    func reopenMeeting(_ event: AgendaEvent) {
        doneMeetings.remove(event.id)
        showMeetings()
    }

    /// Applies `doneMeetings` to the agenda, forgetting old ones (Agenda.hidingDone).
    private func showMeetings() {
        let result = Agenda.hidingDone(calendarEvents, done: doneMeetings, now: .now)
        doneMeetings = result.keep
        UserDefaults.standard.set(Array(doneMeetings), forKey: "meetings.done")
        agenda.events = result.shown
    }

    // MARK: App lock

    func scenePhaseChanged(_ phase: ScenePhase) {
        if phase == .active {
            let after = UserDefaults.standard.object(forKey: "lockAfter") as? Double ?? AppLock.defaultRelockAfter
            if UserDefaults.standard.bool(forKey: "onboarding.done"), AppLock.shouldRelock(awaySince: awaySince, after: after) {
                locked = true
                promptPending = true
            }
            awaySince = nil
        } else if awaySince == nil {
            awaySince = .now
        }
    }

    /// Screen lock and sleep count as away, like leaving the window: on the way back the owner's relock time applies,
    /// so the notch, which never changes the scene phase, can't stay unlocked for whoever sits down next.
    func screenAway() {
        if awaySince == nil { awaySince = .now }
    }

    func screenBack() { scenePhaseChanged(.active) }

    /// Before quitting: sends edits still waiting (a note typed less than a second ago).
    func saveUnsaved() async {
        for id in unsaved { await save(id) }
    }
    var hasUnsaved: Bool { !unsaved.isEmpty }

    private func saveLocalItems() {
        do {
            try LocalItems.save(items)
            if saveProblem == LocalItems.problem { saveProblem = nil }
        } catch {
            saveProblem = LocalItems.problem // shown in the notch; the next change tries again
        }
    }

    func unlockIfPending() async {
        guard locked, promptPending else { return }
        promptPending = false
        await unlock()
    }

    func unlock() async {
        switch await AppLock.unlock(reason: "Unlock Blink") {
        case .unlocked, .unavailable: locked = false
        case .cancelled: break // stay on the lock screen, never a blank app
        }
    }

    // MARK: This device

    private static var platform: String {
        #if os(macOS)
        "macos"
        #else
        "ios"
        #endif
    }

    private static var deviceName: String {
        #if os(macOS)
        Host.current().localizedName ?? "Mac"
        #else
        UIDevice.current.name
        #endif
    }
}
