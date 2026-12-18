// © Pexilim
#if os(macOS)
import AuthenticationServices
import BlinkKit
import SwiftUI

/// Blink for Users' one settings window, opened from the gear in the notch (ADR-0007 §3).
struct UserSettings: View {
    /// Account sits last, with what used to be About; the looks (eyes, notch, widgets) share Customize.
    enum Page: String, CaseIterable, Identifiable {
        case general, calendar, customize, ai, shortcuts, permissions, account
        var id: Self { self }
        var title: String {
            switch self {
            case .general: "General"
            case .calendar: "Calendar"
            case .customize: "Customize"
            case .ai: "AI"
            case .shortcuts: "Shortcuts"
            case .permissions: "Permissions"
            case .account: "Account"
            }
        }
        var icon: String {
            switch self {
            case .general: "gearshape"
            case .calendar: "calendar"
            case .customize: "paintbrush"
            case .ai: "sparkles"
            case .shortcuts: "command"
            case .permissions: "lock.shield"
            case .account: "person.crop.circle"
            }
        }
    }

    @AppStorage("userSettings.page") private var page = Page.customize
    @Environment(AppModel.self) private var app
    /// Before signing in only Account is there; the rest appears once signed in.
    private var pages: [Page] { app.needsAccount ? [.account] : Page.allCases }

    var body: some View {
        NavigationSplitView {
            List(pages, selection: Binding(get: { page }, set: { if let p = $0 { page = p } })) { p in
                Label(p.title, systemImage: p.icon).tag(p)
            }
            .safeAreaInset(edge: .bottom) {
                // Always in reach, never in the way: Blink is free, support is a thank-you that unlocks nothing.
                if let url = Coffee.url, !app.needsAccount {
                    Link(destination: url) {
                        Label("Support Blink", systemImage: "heart.fill")
                            .font(.callout.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(.pink.opacity(0.16), in: .rect(cornerRadius: 8, style: .continuous))
                            .foregroundStyle(.pink)
                    }
                    .buttonStyle(.plain)
                    .help("Blink is free. Your support keeps it going and doesn't change anything in the app.")
                    .padding(10)
                }
            }
            .navigationSplitViewColumnWidth(190)
        } detail: {
            Group {
                switch app.needsAccount ? .account : page {
                case .general: GeneralPage()
                case .calendar: CalendarsPage()
                case .customize: CustomizePage()
                case .ai: AIPage()
                case .shortcuts: ShortcutSettings()
                case .permissions: PermissionsPage()
                case .account: AccountPage()
                }
            }
            .navigationTitle(app.needsAccount ? Page.account.title : page.title)
        }
        .frame(minWidth: 680, idealWidth: 760, minHeight: 460, idealHeight: 540)
    }
}

private struct GeneralPage: View {
    @AppStorage(AppModel.finishSoundKey) private var finishSound = true
    @AppStorage(AppModel.notchSoundKey) private var notchSound = true
    @AppStorage(MeetingRecorder.languageKey) private var language = Locale.current.identifier(.bcp47)
    @State private var openAtLogin = LoginItem.isOn
    @State private var loginProblem: String?

    var body: some View {
        Form {
            Section("Startup") {
                Toggle("Open Blink when you log in", isOn: Binding(get: { openAtLogin }, set: { on in
                    loginProblem = LoginItem.set(on)
                    openAtLogin = LoginItem.isOn
                }))
                if let loginProblem { Text(loginProblem).font(.caption).foregroundStyle(.orange) }
            }
            Section("Sound") {
                Toggle("Play a soft sound when you finish something", isOn: $finishSound)
                Toggle("Play a sound when Blink does something in the notch", isOn: $notchSound)
            }
            Section {
                Picker("You speak", selection: $language) {
                    ForEach(MeetingRecorder.languages, id: \.id) { Text($0.name).tag($0.id) }
                    if !MeetingRecorder.languages.contains(where: { $0.id == language }) {
                        Text(Locale.current.localizedString(forIdentifier: language) ?? language).tag(language)
                    }
                }
            } header: { Text("Dictation") } footer: { Text("Press ⌃⌥D in any app to dictate there.") }
        }
        .formStyle(.grouped)
    }
}

/// Which tabs the open notch shows. Today always shows: it's where the notch opens.
enum NotchTabsShown {
    static let key = "notch.hiddenTabs"
    static func hidden(_ raw: String) -> Set<NotchTab> { Set(raw.split(separator: ",").compactMap { NotchTab(rawValue: String($0)) }) }
    static func raw(_ tabs: Set<NotchTab>) -> String { tabs.map(\.rawValue).sorted().joined(separator: ",") }
}

/// Blink's eyes, the notch and its widgets: one page, three parts.
private struct CustomizePage: View {
    enum Part: String, CaseIterable, Identifiable {
        case eyes, notch, widgets
        var id: Self { self }
        var title: String {
            switch self {
            case .eyes: "Blink's Eyes"
            case .notch: "Notch"
            case .widgets: "Widgets"
            }
        }
    }
    @AppStorage("userSettings.customize") private var part = Part.eyes

    var body: some View {
        VStack(spacing: 0) {
            Picker("Customize", selection: $part) {
                ForEach(Part.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .padding(.top, 14)
            switch part {
            case .eyes: EyesPage()
            case .notch: NotchPage()
            case .widgets: WidgetsPage()
            }
        }
    }
}

private struct NotchPage: View {
    @Environment(AppModel.self) private var app
    @AppStorage(RestStyle.key) private var restStyle = RestStyle.ears
    @AppStorage(NotchTabsShown.key) private var hiddenTabs = ""

    var body: some View {
        Form {
            Section {
                Picker("When nothing is happening", selection: $restStyle) {
                    ForEach(RestStyle.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.radioGroup)
            } header: { Text("At rest") } footer: { Text("Meetings and reminders still appear in the notch.") }
            Section {
                ForEach(NotchTab.allCases.filter { $0 != .today }) { tab in
                    Toggle(tab.title, isOn: Binding(
                        get: { !NotchTabsShown.hidden(hiddenTabs).contains(tab) },
                        set: { on in
                            var hidden = NotchTabsShown.hidden(hiddenTabs)
                            if on { hidden.remove(tab) } else { hidden.insert(tab) }
                            hiddenTabs = NotchTabsShown.raw(hidden)
                        }))
                }
            } header: { Text("Tabs") } footer: { Text("Today is always there: the notch opens on it.") }
            Section {
                Toggle("Show in screenshots and screen sharing", isOn: Bindable(app).notchInRecordings)
            } footer: {
                Text("Turn off to keep your to-dos, notes and meetings out of screen shares and recordings.")
            }
        }
        .formStyle(.grouped)
    }
}

/// Sign in with Apple: free during early access; the account only says who uses Blink, so Pexilim can reach them about
/// Blink itself. Notes, tasks and habits never leave this Mac.
private struct AccountPage: View {
    @Environment(AppModel.self) private var app
    @Environment(\.webAuthenticationSession) private var webAuth
    @State private var working = false
    @State private var problem: String?
    private var version: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(v) (\(b))"
    }

    var body: some View {
        Form {
            if let email = app.accountEmail {
                Section {
                    LabeledContent("Signed in as", value: email)
                    LabeledContent("Plan", value: "Free during early access")
                }
                Section { Button("Sign Out") { Task { await app.signOutOfAccount() } } }
                Section {
                    LabeledContent("Version", value: version)
                    Link("blinkk.app", destination: URL(string: "https://blinkk.app")!)
                } header: { Text("About Blink") } footer: {
                    Text("Your notes, tasks and habits are saved on this Mac. Nothing goes to a Pexilim server.")
                }
                #if NOTCH_EDITION
                UpdatesSection()
                #endif
            } else {
                Section {
                    Button {
                        Task {
                            working = true
                            problem = await app.cloudSignIn { try await $0.signInWithApple { url in
                                try await webAuth.authenticate(using: url, callbackURLScheme: "blink", preferredBrowserSession: .ephemeral)
                            } }
                            working = false
                        }
                    } label: {
                        Label("Continue with Apple", systemImage: "apple.logo").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(working || AppModel.cloud == nil)
                    if working { ProgressView().controlSize(.small).frame(maxWidth: .infinity) }
                    if let problem {
                        Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                    }
                } header: {
                    Text("Sign in to start")
                } footer: {
                    Text("Blink is free during early access. It gets only your email, and you can hide it. Your notes, tasks and habits stay on this Mac.")
                }
            }
        }
        .formStyle(.grouped)
        .onChange(of: problem) { if let problem { AccessibilityNotification.Announcement(problem).post() } }
    }
}

private struct EyesPage: View {
    @AppStorage(EyeStyle.shapeKey) private var shape = EyeStyle.Shape.pill
    @AppStorage(EyeStyle.colourKey) private var colour = EyeStyle.Colour.mood
    @AppStorage(EyeStyle.sizeKey) private var size = EyeStyle.Size.medium
    @AppStorage(EyeStyle.blinksKey) private var blinks = true
    @State private var mood = Mood.idle
    @State private var blinkNow = 0

    var body: some View {
        Form {
            Section {
                // The notch as it sits on the Mac: the eyes either side of the camera, which stays empty.
                BlinkEyes(mood: mood, blinkTrigger: blinkNow, notchGap: 120)
                    .frame(width: 260, height: 38)
                    .background(.black, in: UnevenRoundedRectangle(bottomLeadingRadius: 14, bottomTrailingRadius: 14, style: .continuous))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
                    .background(LinearGradient(colors: [.blue.opacity(0.5), .pink.opacity(0.4)], startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: .rect(cornerRadius: Tokens.Radius.tile, style: .continuous))
                    .onTapGesture { blinkNow += 1 }
                    .accessibilityAction(named: "Blink") { blinkNow += 1 }
            } footer: { Text("Click the preview to make Blink blink.") }
            Section("Look") {
                LabeledContent("Shape") {
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(64), spacing: 8), count: 4), spacing: 8) {
                        ForEach(EyeStyle.Shape.allCases) { s in
                            Button { shape = s } label: {
                                VStack(spacing: 3) {
                                    BlinkEyes(mood: .idle, notchGap: 14, shape: s)
                                        .frame(width: 64, height: 30)
                                        .background(.black, in: .rect(cornerRadius: 8, style: .continuous))
                                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .strokeBorder(.tint, lineWidth: shape == s ? 2 : 0))
                                    Text(s.title).font(.caption).foregroundStyle(shape == s ? .primary : .secondary)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(s.title)
                            .accessibilityAddTraits(shape == s ? .isSelected : [])
                        }
                    }
                }
                LabeledContent("Colour") {
                    HStack(spacing: 10) {
                        ForEach(EyeStyle.Colour.allCases) { c in
                            Button { colour = c } label: {
                                Circle()
                                    .fill(c.color.map { AnyShapeStyle($0) } ?? AnyShapeStyle(AngularGradient(colors: [.blue, .green, .yellow, .orange, .pink, .blue], center: .center)))
                                    .frame(width: 22, height: 22)
                                    .overlay(Circle().strokeBorder(.primary.opacity(colour == c ? 0.9 : 0.15), lineWidth: colour == c ? 2.5 : 1).padding(-4))
                                    .padding(4)
                            }
                            .buttonStyle(.plain)
                            .help(c.title)
                            .accessibilityLabel(c.title)
                            .accessibilityAddTraits(colour == c ? .isSelected : [])
                        }
                    }
                }
                Picker("Size", selection: $size) { ForEach(EyeStyle.Size.allCases) { Text($0.title).tag($0) } }
                    .pickerStyle(.segmented)
            }
            Section {
                Toggle("Blink now and then", isOn: $blinks)
                Picker("Preview a mood", selection: $mood) { ForEach(Mood.allCases) { Text($0.word).tag($0) } }
            } footer: { Text("Mood colour lets the eyes change colour with what Blink is doing.") }
        }
        .formStyle(.grouped)
    }
}

/// The user's own Groq key (ADR-0007 §4): kept in this Mac's Keychain, never on a server.
enum GroqKey {
    private static let keychain = Keychain(service: Bundle.main.bundleIdentifier ?? "blink")
    private static let account = "groq.apiKey"

    static var current: String? {
        guard let data = try? keychain.data(for: account) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Groq keys start with "gsk_"; anything else is a paste mistake.
    static func isValid(_ key: String) -> Bool { key.hasPrefix("gsk_") && key.count > 20 && !key.contains(where: \.isWhitespace) }

    static func save(_ key: String?) throws {
        if let key { try keychain.set(Data(key.utf8), for: account) } else { try keychain.remove(account) }
    }
}

private struct AIPage: View {
    @State private var draft = ""
    @State private var saved = GroqKey.current != nil
    @State private var problem: String?

    var body: some View {
        Form {
            Section {
                if saved {
                    LabeledContent("Groq key", value: "Saved on this Mac")
                    Button("Remove Key", role: .destructive) {
                        do { try GroqKey.save(nil); saved = false } catch { problem = "Couldn't remove the key. Try again." }
                    }
                } else {
                    SecureField("Groq key", text: $draft, prompt: Text("gsk_…"))
                    Button("Save Key") {
                        let key = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard GroqKey.isValid(key) else { problem = "That doesn't look like a Groq key. It starts with gsk_."; return }
                        do { try GroqKey.save(key); saved = true; draft = ""; problem = nil } catch { problem = "Couldn't save the key in the Keychain. Try again." }
                    }
                    .disabled(draft.isEmpty)
                    Link("Get a free key at console.groq.com", destination: URL(string: "https://console.groq.com/keys")!)
                }
                if let problem { Text(problem).font(.caption).foregroundStyle(.orange) }
            } header: { Text("Your Groq key") } footer: {
                Text("Without a key, Blink answers and dictates with Apple's model on this Mac. With your free Groq key, answers and dictation get stronger. The key stays in this Mac's Keychain.")
            }
        }
        .formStyle(.grouped)
    }
}

private struct PermissionsPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Form {
            Section {
                LabeledContent("Calendar and Reminders") {
                    Button("Open System Settings") { openPrivacy("Privacy_Calendars") }
                }
                LabeledContent("Microphone, for dictation") {
                    Button("Open System Settings") { openPrivacy("Privacy_Microphone") }
                }
            }
        }
        .formStyle(.grouped)
    }
}

/// Which widgets the Today tab shows, and in what order (drag to reorder).
private struct WidgetsPage: View {
    @AppStorage(NotchWidget.key) private var raw = NotchWidget.defaultRaw

    /// The shown ones in their order, then the hidden ones.
    private var all: [NotchWidget] {
        let shown = NotchWidget.shown(raw)
        return shown + NotchWidget.allCases.filter { !shown.contains($0) }
    }

    var body: some View {
        Form {
            Section {
                List {
                    ForEach(all) { widget in
                        VStack(alignment: .leading, spacing: 8) { // one row per widget, so drag still moves the pair
                            Toggle(isOn: Binding(get: { NotchWidget.shown(raw).contains(widget) }, set: { on in
                                var shown = NotchWidget.shown(raw).filter { $0 != widget }
                                if on { shown.insert(widget, at: min(all.firstIndex(of: widget) ?? shown.count, shown.count)) }
                                raw = shown.map(\.rawValue).joined(separator: ",")
                            })) {
                                Label(widget.title, systemImage: widget.icon)
                            }
                            .toggleStyle(.switch)
                            // How it looks in the notch, faded while it's off.
                            NotchWidgetPreview(widget: widget)
                                .frame(maxWidth: widget.isSmall ? 270 : 540, alignment: .leading)
                                .opacity(NotchWidget.shown(raw).contains(widget) ? 1 : 0.35)
                                .padding(.bottom, 10)
                                .accessibilityHidden(true)
                        }
                    }
                    .onMove { from, to in
                        var order = all
                        order.move(fromOffsets: from, toOffset: to)
                        let shown = Set(NotchWidget.shown(raw))
                        raw = order.filter(shown.contains).map(\.rawValue).joined(separator: ",")
                    }
                }
            } footer: {
                Text("Widgets show in the Today tab when they have something to show. Drag to change the order; two small ones share a row. Music asks once to see what Music or Spotify is playing, and Weather asks once for your location.")
            }
        }
        .formStyle(.grouped)
    }
}

private func openPrivacy(_ pane: String) {
    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") { NSWorkspace.shared.open(url) }
}

/// Apple's calendars and reminders, and Google Calendar signed in on this Mac (for its events and Meet calls).
private struct CalendarsPage: View {
    @Environment(AppModel.self) private var model
    @State private var connecting = false
    @State private var problem: String?

    var body: some View {
        Form {
            Section {
                switch model.calendarAccess {
                case .granted:
                    LabeledContent("Calendar and Reminders", value: "Allowed")
                case .notAsked:
                    LabeledContent("Calendar and Reminders") {
                        Button("Allow") { Task { await model.connectCalendar() } }
                    }
                case .denied:
                    LabeledContent("Calendar and Reminders") {
                        Button("Open System Settings") { openPrivacy("Privacy_Calendars") }
                    }
                }
            } header: {
                Text("Apple")
            } footer: {
                Text("To-dos you add are saved in Reminders, so they reach your iPhone.")
            }
            if GoogleSignIn.client != nil {
                Section {
                    if let account = model.googleAccount {
                        LabeledContent("Connected as", value: account)
                        Button("Disconnect Google", role: .destructive) {
                            Task { problem = await model.disconnectGoogle() }
                        }
                    } else {
                        LabeledContent("Google Calendar") {
                            Button(connecting ? "Waiting for Google…" : "Connect") {
                                connecting = true
                                problem = nil
                                Task { problem = await model.connectGoogleOneClick(); connecting = false }
                            }
                            .disabled(connecting)
                        }
                    }
                    if let problem { Text(problem).foregroundStyle(.red) }
                } header: {
                    Text("Google")
                } footer: {
                    Text("Your Google events show in Today and To-do, and Meet in the bar books Google Meet calls. Google's sign-in stays on this Mac; nothing goes to Pexilim.")
                }
            }
        }
        .formStyle(.grouped)
    }
}

#endif
