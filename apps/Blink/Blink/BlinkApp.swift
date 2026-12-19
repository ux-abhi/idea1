// © Pexilim
import BlinkKit
import SwiftUI

@main
struct BlinkApp: App {
    @State private var model: AppModel
    #if os(macOS) && NOTCH_EDITION
    init() {
        let model = AppModel()
        _model = State(initialValue: model)
        AppDelegate.notchModel = model // no window starts it: the app delegate does, at launch
    }
    #else
    init() { _model = State(initialValue: AppModel()) }
    #endif
    @Environment(\.scenePhase) private var scenePhase
    #if os(macOS)
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @AppStorage(RestStyle.key) private var restStyle = RestStyle.ears
    #endif

    var body: some Scene {
        #if !NOTCH_EDITION
        WindowGroup(id: "main") {
            RootView()
                .environment(model)
                #if os(macOS)
                .environment(appDelegate.clipboard) // Settings opens as a sheet in this window and needs it
                #endif
                .onChange(of: scenePhase, initial: true) { _, phase in model.scenePhaseChanged(phase) }
                .task {
                    #if os(macOS)
                    appDelegate.startNotch(model)
                    #endif
                    await model.load()
                }
        }
        #if os(macOS)
        // blink://signin goes to the app delegate; no scene opens a window for a link (each would stack another copy).
        .handlesExternalEvents(matching: [])
        .defaultSize(width: 1120, height: 700) // sidebar, Inbox list, a readable mail and the Blink panel side by side
        .commands {
            HelpCommands()
            // ⌘, opens Settings in the Blink window (a sheet), so a full-screen window stays put.
            CommandGroup(replacing: .appSettings) { Button("Settings…") { model.openSettings() }.keyboardShortcut(",") }
            CommandGroup(after: .help) {
                if model.onCloud { Button("Send Feedback…") { model.openFeedback() }.disabled(model.email == nil) }
            }
        }
        #endif

        #if os(macOS)
        Window("Keyboard Shortcuts", id: "shortcuts") { ShortcutsView() }
            .windowResizability(.contentSize)
            .handlesExternalEvents(matching: [])
        // The first-run tour, in its own borderless window, like a product film.
        Window("Meet Blink", id: "tour") { MeetBlinkTour().environment(model) }
            .windowStyle(.hiddenTitleBar)
            .defaultPosition(.center)
            .handlesExternalEvents(matching: [])
        #endif
        #endif // !NOTCH_EDITION

        #if os(macOS)
        Settings {
            #if NOTCH_EDITION
            UserSettings().environment(model).environment(appDelegate.clipboard)
            #else
            SettingsRoot().environment(model).environment(appDelegate.clipboard)
            #endif
        }
        #endif

        #if os(macOS)
        // VoiceOver can't reach the floating notch panel; the menu bar icon is its entry point (§36.2).
        // "Hidden" hides it too, except while VoiceOver is on: then it's the only way in.
        MenuBarExtra("Blink", systemImage: "eyes", isInserted: .constant(restStyle != .hidden || NSWorkspace.shared.isVoiceOverEnabled)) {
            MenuBarContent(showNotch: { appDelegate.showNotch() }, ask: { appDelegate.askBlink() },
                           clipboard: { appDelegate.showClipboard() }, search: { appDelegate.showSearch() })
                .environment(model)
        }
        #endif
    }
}

#if os(macOS)
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var notch: NotchController?
    private weak var app: AppModel?
    let clipboard = ClipboardStore()
    /// The notch edition's model, handed over by BlinkApp.init.
    static var notchModel: AppModel?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let model = Self.notchModel {
            startNotch(model)
            model.settingsOpener = { [weak self] in self?.showSettings() }
            model.onboardingOpener = { [weak self] in self?.showOnboarding() }
            // Blink for Users opens at login unless someone turns it off: set once, the first time it runs, so turning it
            // off in Settings (or System Settings › Login Items) sticks.
            #if NOTCH_EDITION
            _ = Updater.controller // starts Sparkle's daily check
            #endif
            if !UserDefaults.standard.bool(forKey: "user.loginItem.defaulted") {
                UserDefaults.standard.set(true, forKey: "user.loginItem.defaulted")
                LoginItem.set(true)
            }
            Task {
                await model.load()
                if model.needsAccount || !UserDefaults.standard.bool(forKey: "user.onboarding.done") { showOnboarding() }
                #if NOTCH_EDITION
                let defaults = UserDefaults.standard
                if let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
                    let note = UpdateNotice.text(last: defaults.string(forKey: "user.lastVersion"), current: current,
                                                 onboarded: defaults.bool(forKey: "user.onboarding.done"))
                    defaults.set(current, forKey: "user.lastVersion")
                    if let note { model.announce(note) }
                }
                #endif
                #if DEBUG
                // Looking at the open notch without a click: `open … --args -BlinkOpenNotch -notch.tab tasks`.
                if ProcessInfo.processInfo.arguments.contains("-BlinkOpenNotch") { showNotch() }
                if ProcessInfo.processInfo.arguments.contains("-BlinkOpenSettings") { showSettings() }
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("-BlinkTour") { showTour() } // to look at it without onboarding
                #endif
                #endif
            }
        }
        #if DEBUG
        VoiceActions.selfTestIfAsked()
        #endif
        // The Services menu entries in Info.plist call addTask and saveNote below.
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()
        // shortcut: removes the old post pictures (posts became cards on 2026-11-26), delete this line after 2027-03.
        try? FileManager.default.removeItem(at: URL.applicationSupportDirectory.appending(path: "Blink/media", directoryHint: .isDirectory))
    }

    /// ⌘Q right after typing: wait (a few seconds at most) for unsent edits rather than lose them.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let app, app.hasUnsaved else { return .terminateNow }
        Task {
            await app.saveUnsaved()
            sender.reply(toApplicationShouldTerminate: true)
        }
        // Offline, a save can hang: quit anyway after 4 s (whichever reply comes first ends the app).
        Task {
            try? await Task.sleep(for: .seconds(4))
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    /// blink://signin from a browser tab Blink didn't open (a new Supabase account confirmed by email). Taken here, not
    /// with onOpenURL, which opens a window per link. Only sign-in links; the waiting sign-in checks the state.
    func application(_ application: NSApplication, open urls: [URL]) {
        if let url = urls.last(where: { $0.scheme == "blink" && $0.host == "signin" }) { app?.openedSignin = url }
    }

    func startNotch(_ app: AppModel) {
        self.app = app
        if notch == nil { notch = NotchController(app: app, clipboard: clipboard) }
        app.notchAction = { [weak self] action in
            switch action {
            case .open: self?.showNotch()
            case .chat: self?.askBlink()
            case .clipboard: self?.showClipboard()
            }
        }
    }

    // MARK: Services menu: text selected in any app

    /// Services › Add to Blink as Task: the first line, with any date in it ("send invoice friday").
    @objc func addTask(_ pasteboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        guard let app else { error.pointee = "Blink isn't ready yet. Try again in a moment."; return }
        guard let text = Self.serviceText(pasteboard) else { error.pointee = "Select some text first."; return }
        let parsed = TaskInput.parse(String(text.split(whereSeparator: \.isNewline).first ?? "").prefix(200).description)
        guard !parsed.title.isEmpty else { error.pointee = "Select some text first."; return }
        app.create(.task, title: parsed.title, due: parsed.due)
        app.announce("Added to Blink: \(parsed.title)")
    }

    /// Services › Save to Blink as Note: the first line is its title, the rest its text.
    @objc func saveNote(_ pasteboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        guard let app else { error.pointee = "Blink isn't ready yet. Try again in a moment."; return }
        guard let text = Self.serviceText(pasteboard) else { error.pointee = "Select some text first."; return }
        let note = ServiceNote.split(text)
        app.create(.note, title: note.title, body: note.body)
        app.announce("Saved to Blink: \(note.title.isEmpty ? "a note" : note.title)" + (note.trimmed ? " (trimmed to 20,000 characters)" : ""))
    }

    /// Text from another app, trimmed; nil when there's none (it comes from outside, so it's capped above too).
    private static func serviceText(_ pasteboard: NSPasteboard) -> String? {
        let text = pasteboard.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return text.isEmpty ? nil : text
    }

    private var settingsWindow: NSWindow?

    /// The notch edition's one settings window (ADR-0007 §3), opened from the gear in the notch.
    func showSettings() {
        guard let app else { return }
        if settingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: UserSettings().environment(app).environment(clipboard)))
            window.title = "Blink Settings"
            window.styleMask.insert(.fullSizeContentView) // the sidebar's glass runs up under the title bar
            window.titlebarAppearsTransparent = true
            window.isReleasedWhenClosed = false
            settingsWindow = window
        }
        NSApp.activate()
        settingsWindow?.center()
        settingsWindow?.makeKeyAndOrderFront(nil)
        // A menu-bar-only app isn't always made active by activate(): bring the window up over the app in front anyway.
        settingsWindow?.orderFrontRegardless()
    }

    private var onboardingWindow: NSWindow?
    private var tourWindow: NSWindow?

    /// The notch edition's first run: one big black window (UserOnboarding), then the tour.
    func showOnboarding() {
        guard let app else { return }
        if onboardingWindow == nil {
            let view = UserOnboarding { [weak self] in self?.finishOnboarding() }.environment(app)
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.backgroundColor = .black
            window.isReleasedWhenClosed = false
            onboardingWindow = window
        }
        // Nearly the whole screen, like a full-screen app, without moving to a separate Space.
        if let screen = NSScreen.main { onboardingWindow?.setFrame(screen.visibleFrame, display: true) }
        NSApp.activate()
        onboardingWindow?.makeKeyAndOrderFront(nil)
        onboardingWindow?.orderFrontRegardless()
    }

    private func finishOnboarding() {
        UserDefaults.standard.set(true, forKey: "user.onboarding.done")
        onboardingWindow?.close()
        showTour()
    }

    func showTour() {
        guard let app else { return }
        let tour = MeetBlinkTour(onFinish: { [weak self] in self?.tourWindow?.close() }).environment(app)
        let window = NSWindow(contentViewController: NSHostingController(rootView: tour))
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        // Like a film: only the close button, which skips it.
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        window.center()
        tourWindow = window
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    func showNotch() { notch?.open() }
    func askBlink() { notch?.toggleChat() }
    func showClipboard() { notch?.toggleClipboard() }
    func showSearch() { notch?.toggleSearch() }
}

/// The menu bar menu: the notch's status and actions, reachable by VoiceOver and the keyboard.
struct MenuBarContent: View {
    @Environment(AppModel.self) private var model
    let showNotch: () -> Void
    let ask: () -> Void
    let clipboard: () -> Void
    let search: () -> Void
    // Read so the menu shows a shortcut changed in Settings › Shortcuts right away.
    @AppStorage(BlinkShortcut.ask.defaultsKey) private var askKeys: Data?
    @AppStorage(BlinkShortcut.clipboard.defaultsKey) private var clipboardKeys: Data?
    @AppStorage(BlinkShortcut.search.defaultsKey) private var searchKeys: Data?
    @AppStorage(BlinkShortcut.notes.defaultsKey) private var notesKeys: Data?
    @AppStorage(BlinkShortcut.dictate.defaultsKey) private var dictateKeys: Data?
    @AppStorage(BlinkShortcut.command.defaultsKey) private var commandKeys: Data?
    @AppStorage(AssistantName.key) private var name: String?

    var body: some View {
        if model.needsAccount {
            Button("Sign In to Start…") { model.askToSignIn() }
            Divider()
            Button("Quit Blink") { NSApp.terminate(nil) }.keyboardShortcut("q")
        } else {
            menu
        }
    }

    @ViewBuilder private var menu: some View {
        if model.locked {
            Text("Blink is locked")
        } else {
            Text(model.agenda.statusLine(now: .now, tasks: model.dueTasks))
        }
        if !model.locked, !model.pending.isEmpty {
            Text(model.pending.count == 1 ? "1 waiting for you" : "\(model.pending.count) waiting for you")
        }
        if let timer = model.timer {
            Text("\(timer.label): \(FocusTimer.clock(timer.remaining(now: .now))) left\(timer.isPaused ? " (paused)" : "")")
        }
        Divider()
        Button("Ask \(AssistantName.current)…", action: ask)
            .keyboardShortcut(BlinkShortcut.ask.combo?.keyboardShortcut)
        Button("Clipboard…", action: clipboard)
            .keyboardShortcut(BlinkShortcut.clipboard.combo?.keyboardShortcut)
        Button("Search…", action: search)
            .keyboardShortcut(BlinkShortcut.search.combo?.keyboardShortcut)
        // Also VoiceOver's way in: everything the notch's right-click menu and the shortcuts can start.
        if model.has(.meetingRecording) {
            Button(model.noteTaker.isRunning ? "Stop and Save Meeting Notes" : "Take Meeting Notes") { Task { await model.toggleNotes() } }
                .keyboardShortcut(BlinkShortcut.notes.combo?.keyboardShortcut)
        }
        Button(model.dictation.isListening && model.dictation.purpose == .type ? "Type What I Said" : "Dictate") { Task { await model.toggleDictation() } }
            .keyboardShortcut(BlinkShortcut.dictate.combo?.keyboardShortcut)
        if model.has(.voiceCommands) {
            Button(model.dictation.isListening && model.dictation.purpose == .command ? "Do It Now" : "Voice Command…") { Task { await model.toggleCommand() } }
                .keyboardShortcut(BlinkShortcut.command.combo?.keyboardShortcut)
        }
        Button("Start Focus (25 min)") { model.startFocus() }
        Menu("Timer") {
            ForEach([5, 10, 15, 30, 60], id: \.self) { m in Button("\(m) min") { model.startTimer(minutes: Double(m)) } }
        }
        if model.timer != nil { Button("Stop Timer") { model.stopTimer() } }
        Divider()
        if !AppModel.isNotchEdition { // no server to sync with, no main window
            Button("Sync Now") { Task { await model.refresh() } }
                .disabled(model.status == .checking)
        }
        Button("Show in Notch", action: showNotch)
        if !AppModel.isNotchEdition {
            Button("Open Blink") { model.showWindow() }
        }
        Button("Settings…") { model.openSettings() }
            .keyboardShortcut(",")
        Divider()
        Button("Quit Blink") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}
#endif

struct RootView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("onboarding.done") private var onboardingDone = false
    #if os(macOS)
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow
    #endif

    var body: some View {
        content
            #if os(macOS)
            // The notch and setup prompts open Settings through this, even when the window is locked or closed later.
            .onAppear {
                let open = openSettings, window = openWindow
                model.settingsOpener = { open() }
                model.windowOpener = { window(id: "main") }
            }
            #endif
    }

    @ViewBuilder
    private var content: some View {
        // The lock replaces the content rather than covering it, so nothing renders behind it.
        if model.locked {
            LockView()
        } else if model.screen == .home && onboardingDone {
            #if os(macOS)
            MainWindow()
            #else
            NavigationStack { HomeView() }
            #endif
        } else {
            // First run, or signed out: the onboarding owns the window (server, sign-in, calendar, about you).
            OnboardingView()
        }
    }
}
