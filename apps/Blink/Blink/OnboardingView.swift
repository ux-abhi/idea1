// © Pexilim
import AuthenticationServices
import BlinkKit
import SwiftUI

/// First run (ARCHITECTURE §36.2, ADR-0006 §6), dressed like blinkk.app's dark bands: Welcome → Sign in with Apple
/// (Blink Cloud) → Your calendars (Apple and Google on one screen) → Your AI (own Groq key, optional) → Almost ready. Builds without Blink Cloud, and "Use your own server
/// instead", add the Server step. The value moment is the owner's real next meeting, shown in the Calendar step and in
/// the notch 10 minutes before. Habits and the rest are set up later from Today's setup ring, where they're needed. This view replaces the app's root
/// until it's done, so nothing of the real app renders behind it.
struct OnboardingView: View {
    enum Step: Int, CaseIterable { case welcome, server, account, calendar, ai, about }

    @Environment(AppModel.self) private var model
    @AppStorage("onboarding.welcomed") private var welcomed = false
    @AppStorage("onboarding.done") private var done = false
    @AppStorage("onboarding.calendarSeen") private var calendarSeen = false
    @AppStorage("onboarding.aiSeen") private var aiSeen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Where the owner is: the server and sign-in steps follow the app's real state, so a relaunch resumes in place.
    private var step: Step {
        #if DEBUG
        if let forced = DocsShot.step.flatMap({ name in Step.allCases.first { "\($0)" == name } }) { return forced }
        #endif
        return switch model.screen {
        case .loading, .connect: welcomed ? .server : .welcome
        case .signIn: .account
        case .home: !calendarSeen ? .calendar : !aiSeen ? .ai : .about
        }
    }

    /// The steps the dots count: no Server step on Blink Cloud builds (unless the owner picked their own server).
    private var dots: [Step] {
        Step.allCases.filter { $0 == step || ($0 != .welcome && !($0 == .server && AppModel.cloud != nil)) }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if model.screen == .loading {
                ProgressView()
            } else {
                VStack(spacing: 22) {
                    Group {
                        switch step {
                        case .welcome: WelcomeStep {
                            // Blink Cloud is the way in (ADR-0006 §6): straight to Sign in with Apple, no server to pick.
                            // Welcomed only after connecting, so the Server step doesn't flash by; if it fails, it shows.
                            guard let cloud = AppModel.cloud else { welcomed = true; return }
                            Task { try? await model.connect(url: cloud.url, key: cloud.key); welcomed = true }
                        }
                        case .server: ServerStep()
                        case .account: AccountStep()
                        case .calendar: CalendarStep { calendarSeen = true }
                        case .ai: AIStep { aiSeen = true }
                        case .about: AboutStep { done = true; model.showShortcutTips() }
                        }
                    }
                    .frame(maxWidth: 480)
                    .transition(reduceMotion ? .opacity : .asymmetric(insertion: .offset(y: 16).combined(with: .opacity), removal: .opacity))
                    // Progress sits under the step, where the eye ends after reading it.
                    if step != .welcome { StepDots(current: (dots.firstIndex(of: step) ?? 0) + 1, count: dots.count).padding(.top, 8) }
                }
                .padding(40)
                .animation(reduceMotion ? .easeInOut(duration: 0.2) : Tokens.Motion.content.animation, value: step)
            }
        }
        // The site's dark band: black, white type, Blink's eyes. Dark here whatever the Mac's appearance.
        .environment(\.colorScheme, .dark)
        .foregroundStyle(.white)
    }
}

/// "Step 2 of 4" as dots.
private struct StepDots: View {
    let current: Int
    let count: Int

    var body: some View {
        HStack(spacing: 8) {
            ForEach(1...count, id: \.self) { i in
                Capsule().fill(i <= current ? Color.white : Color.white.opacity(0.22))
                    .frame(width: i == current ? 22 : 7, height: 7)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(current) of \(count)")
    }
}

/// One step, the way blinkk.app sets a section: big bold title, a muted line under it, then the content. Centred steps
/// sit straight on the black; the own-server forms (left-aligned) go on a dark tile so their fields read as a group.
private struct StepCard<Content: View>: View {
    let title: String
    let subtitle: String
    var centered = true
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 28) {
            VStack(spacing: 10) {
                Text(title).font(.system(size: 40, weight: .bold)).tracking(-0.6)
                Text(subtitle).font(.title3).foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            if centered {
                VStack(spacing: 14) { content }.frame(maxWidth: .infinity)
            } else {
                VStack(alignment: .leading, spacing: 14) { content }.blinkTile()
            }
        }
    }
}

/// The site's dark tile: a soft grey lift off the black, big round corners.
private struct BlinkTile: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(LinearGradient(colors: [Color(nsColor: .systemGray).opacity(0.22), Color(nsColor: .systemGray).opacity(0.12)],
                                       startPoint: .top, endPoint: .bottom),
                        in: .rect(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(.white.opacity(0.06)))
    }
}

extension View {
    fileprivate func blinkTile() -> some View { modifier(BlinkTile()) }
}

/// blinkk.app's button: a 48-point blue pill with white type that gives a little on press.
private struct PillButtonStyle: ButtonStyle {
    var white = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(white ? .black : .white)
            .frame(maxWidth: 320, minHeight: 48)
            .padding(.horizontal, 24)
            .background(white ? Color.white : Color.blue, in: .capsule)
            .opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .animation(reduceMotion ? nil : Tokens.Motion.success.animation, value: configuration.isPressed)
            .contentShape(.capsule)
            .pointerStyle(isEnabled ? .link : nil) // a hand over things you can click, like the site's buttons
    }
}

/// The quiet second choice under the pill: plain text, no box.
private struct QuietLinkStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout)
            .foregroundStyle(.secondary)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(.rect)
            .pointerStyle(isEnabled ? .link : nil)
    }
}

extension ButtonStyle where Self == PillButtonStyle {
    fileprivate static var pill: PillButtonStyle { .init() }
    fileprivate static func pill(white: Bool) -> PillButtonStyle { .init(white: white) }
}
extension ButtonStyle where Self == QuietLinkStyle { fileprivate static var quiet: QuietLinkStyle { .init() } }

/// Blink's eyes on the black, as the hero of a step.
private struct HeroEyes: View {
    var mood: Mood = .morning
    var size: CGFloat = 1
    @State private var blink = 0

    var body: some View {
        BlinkEyes(mood: mood, blinkTrigger: blink)
            .frame(width: 150 * size, height: 66 * size)
            .accessibilityHidden(true)
            .task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(3.5))
                    blink += 1
                }
            }
    }
}

// MARK: Steps

private struct WelcomeStep: View {
    let next: () -> Void
    @State private var starting = false

    var body: some View {
        VStack(spacing: 36) {
            VStack(spacing: 18) {
                HeroEyes(size: 1.2)
                VStack(spacing: 4) {
                    Text("Hi, I'm").font(.title2).foregroundStyle(.secondary)
                    Text("Blink").font(.system(size: 88, weight: .bold)).tracking(-2)
                }
                Text("Your assistant in the MacBook's notch. Your day, tasks and notes, one glance up.")
                    .font(.title3).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 400)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(alignment: .top, spacing: 22) {
                point("calendar.badge.clock", "Your day", "Meetings and tasks, right when they matter.")
                point("lock.shield", "Yours", AppModel.cloud == nil ? "On your own server." : "Private, never sold.")
                point("hand.raised", "Asks first", "Nothing is sent without your OK.")
            }
            VStack(spacing: 12) {
                Button {
                    starting = true
                    next()
                } label: {
                    if starting { ProgressView().controlSize(.small).tint(.white).accessibilityLabel("Starting") } else { Text("Get Started") }
                }
                .buttonStyle(.pill)
                .keyboardShortcut(.defaultAction)
                Text("About 2 minutes").font(.footnote).foregroundStyle(.tertiary)
            }
        }
    }

    private func point(_ symbol: String, _ title: String, _ text: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.title2).foregroundStyle(.white).accessibilityHidden(true)
            Text(title).font(.headline)
            Text(text).font(.callout).foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

private struct ServerStep: View {
    @Environment(AppModel.self) private var model
    @State private var manual = ServerInstaller.helper == nil

    /// Blink Cloud builds hide every own-server choice behind one quiet link (ADR-0006 §6: Blink Cloud only).
    @State private var ownServer = false

    var body: some View {
        if let cloud = AppModel.cloud, !ownServer {
            VStack(spacing: 28) {
                HeroEyes(size: 0.8)
                StepCard(title: "Sign in to Blink", subtitle: "Your tasks, notes and habits sync through Blink Cloud.") {
                    Button("Continue") { Task { try? await model.connect(url: cloud.url, key: cloud.key) } }
                        .buttonStyle(.pill)
                        .keyboardShortcut(.defaultAction)
                    // shortcut: own server kept for development only; remove the link before the public DMG.
                    Button("Use your own server instead") { ownServer = true }.buttonStyle(.quiet)
                }
            }
        } else {
            ownServerCard
        }
    }

    private var ownServerCard: some View {
        StepCard(title: "Your own server",
                 subtitle: "Blink keeps your notes and tasks in your own private space online. Not even we can read them.", centered: false) {
            if AppModel.cloud != nil {
                Button("Back to Blink Cloud") { ownServer = false }.buttonStyle(.borderless)
            }
            // Back after Restart Setup or a switch: one click to the server this Mac used, nothing to look up.
            if let previous = model.previousServer {
                Button {
                    Task { try? await model.connect(url: previous.url.absoluteString, key: previous.publishableKey) }
                } label: {
                    Label("Reconnect to \(previous.host)", systemImage: "arrow.uturn.backward.circle").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).controlSize(.large)
                Text("Your data is still there. Or set up another server below.").font(.caption).foregroundStyle(.secondary)
            }
            if manual {
                ConnectView()
                    .frame(minHeight: 230, maxHeight: 340)
                DisclosureGroup("Where do I find these?") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("This is for a server Blink already set up (on another Mac, say). A new, empty project won't work: use “Create a new server for me” instead.")
                            .foregroundStyle(.secondary)
                        Text("1. Open your Blink project at supabase.com.")
                        Text("2. Project URL: press Connect at the top of the project (or Project Settings › Data API), and copy the URL that ends in .supabase.co.")
                        Text("3. Publishable key: Project Settings › API Keys, the key that starts with sb_publishable_.")
                    }
                    .font(.callout)
                    .padding(.top, 6)
                }
                if ServerInstaller.helper != nil {
                    Button("Create a new server for me instead") { manual = false }.buttonStyle(.borderless)
                }
            } else {
                CreateServer { manual = true }
            }
        }
    }
}

/// The Sign in step's one click: sign in with Supabase, and Blink makes this server's login (or gives the existing one a
/// fresh password kept in this Mac's Keychain) and signs in. No user to create by hand, no password to remember.
private struct SupabaseSignIn: View {
    @Environment(AppModel.self) private var model
    @Environment(\.webAuthenticationSession) private var webAuth
    @State private var installer = ServerInstaller()
    @State private var signingIn = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                Task { await start() }
            } label: {
                if installer.working || signingIn {
                    HStack(spacing: 8) { ProgressView().controlSize(.small); Text(installer.step == .lock ? "Making your login (about 30 seconds)…" : "Signing in…") }
                        .frame(maxWidth: .infinity)
                } else {
                    Label("Sign in with Supabase", systemImage: "person.badge.key").frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(installer.working || signingIn || ServerInstaller.helper == nil)
            if let problem = installer.problem {
                Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.callout)
            }
        }
    }

    private func start() async {
        guard let url = installer.startURL() else { return }
        signingIn = true
        defer { signingIn = false }
        do {
            let callback = try await webAuth.blinkSignIn(url, for: installer.pkce, model: model)
            let token = try await installer.token(from: callback)
            await installer.signInToExisting(token: token, model: model)
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            // Closing the sign-in window is not a problem worth a message.
        } catch {
            installer.fail((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
        }
    }
}

/// One click: sign in with Supabase, and Blink makes the server, sets it up and signs you in.
private struct CreateServer: View {
    @Environment(AppModel.self) private var model
    @Environment(\.webAuthenticationSession) private var webAuth
    @State private var installer = ServerInstaller()
    /// The browser sign-in is open; a second click would start a new attempt and void this one.
    @State private var signingIn = false
    let useExisting: () -> Void

    var body: some View {
        if installer.working || installer.step != nil && installer.problem == nil {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(ServerInstaller.Step.allCases, id: \.self) { step in
                    let current = installer.step?.rawValue ?? 0
                    HStack(spacing: 10) {
                        if step.rawValue < current {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        } else if step.rawValue == current {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "circle").foregroundStyle(.tertiary)
                        }
                        Text(step.title).foregroundStyle(step.rawValue <= current ? .primary : .secondary)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(step.rawValue < current ? "Done" : step.rawValue == current ? "In progress" : "Waiting")
                }
                Text("Keep Blink open. This takes about 3 minutes.").font(.caption).foregroundStyle(.secondary)
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Label("Blink creates your own private server and signs you in. No passwords to make up.", systemImage: "server.rack")
                Label("Chat works right away, free and on this Mac. A free Groq key makes it smarter later.", systemImage: "sparkles")
                if let problem = installer.problem {
                    Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.callout)
                }
                Button {
                    Task { await start() }
                } label: {
                    Label(installer.problem == nil ? "Create My Server" : "Try Again", systemImage: "server.rack")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .disabled(signingIn)
                // The sign-up email's confirm link opens in a new tab, which can't hand the sign-in back to Blink.
                Text("Opens Supabase, the free service that hosts it; Blink does the rest. New to Supabase? Make your account at supabase.com and confirm your email first. We never see your account.")
                    .font(.caption).foregroundStyle(.secondary)
                // Hidden while setup runs: switching away mid-install would hide its progress, not stop it.
                if !signingIn { Button("I already have a server", action: useExisting).buttonStyle(.borderless) }
            }
        }
    }

    private func start() async {
        guard let url = installer.startURL() else { return }
        signingIn = true
        defer { signingIn = false }
        do {
            let callback = try await webAuth.blinkSignIn(url, for: installer.pkce, model: model)
            let token = try await installer.token(from: callback)
            await installer.install(token: token, model: model)
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            // Closing the sign-in window is not a problem worth a message.
        } catch {
            installer.fail((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
        }
    }
}

private struct AccountStep: View {
    @Environment(AppModel.self) private var model
    /// Open when this Mac already knows the login, so it signs in by itself; otherwise folded under the one main button.
    @State private var withEmail: Bool?

    var body: some View {
        if model.onCloud {
            VStack(spacing: 28) {
                HeroEyes(size: 0.8)
                StepCard(title: "Sign in to Blink", subtitle: "New here? Signing in makes your account.") {
                    CloudSignIn()
                    // shortcut: own server kept for development only; remove the link before the public DMG.
                    Button("Use your own server instead") { Task { await model.useDifferentServer() } }.buttonStyle(.quiet)
                }
            }
        } else {
            ownServer
        }
    }

    private var ownServer: some View {
        StepCard(title: "Sign in", subtitle: "Sign in with the Supabase account that owns your server. Blink remembers it on this Mac.", centered: false) {
            // Without the sign-in helper (some builds) the Supabase button can't work: email is the way, shown open.
            if ServerInstaller.helper != nil { SupabaseSignIn() }
            DisclosureGroup("Sign in with email instead",
                            isExpanded: Binding(get: { withEmail ?? (model.savedLogin != nil || ServerInstaller.helper == nil) }, set: { withEmail = $0 })) {
                SignInView()
                    .frame(minHeight: 200, maxHeight: 300)
            }
            Button("Wrong server? Use a different one") { Task { await model.useDifferentServer() } }
                .buttonStyle(.borderless).font(.callout)
        }
    }
}

/// Blink Cloud: Sign in with Apple, which makes the account on first use (ADR-0006).
private struct CloudSignIn: View {
    // shortcut: Google and the emailed code are hidden, not deleted; remove them once Apple-only has shipped a release.
    private static let otherWays = false
    @Environment(AppModel.self) private var model
    @Environment(\.webAuthenticationSession) private var webAuth
    @State private var address = ""
    @State private var code = ""
    @State private var codeSent = false
    @State private var working = false
    @State private var problem: String?
    @FocusState private var codeFocused: Bool

    var body: some View {
        VStack(spacing: 10) {
            // Apple's own button can't be 48 points tall on the Mac; the guidelines allow this: Apple logo, "Continue
            // with Apple", white on dark, the same pill as every other step.
            Button {
                run { await model.cloudSignIn { try await $0.signInWithApple { url in
                    try await webAuth.authenticate(using: url, callbackURLScheme: "blink", preferredBrowserSession: .ephemeral)
                } } }
            } label: {
                Label("Continue with Apple", systemImage: "apple.logo")
            }
            .buttonStyle(.pill(white: true))
            .keyboardShortcut(.defaultAction)
            .disabled(working)
            Text("Blink gets only your email, and you can hide it.").font(.footnote).foregroundStyle(.tertiary)
            if Self.otherWays { otherWaysToSignIn }
            if working { ProgressView().controlSize(.small) }
            if let problem {
                Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.callout)
            }
        }
    }

    @ViewBuilder private var otherWaysToSignIn: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider().padding(.vertical, 4)
            if let google = GoogleSignIn.client {
                Button {
                    run { await model.cloudSignIn { server in
                        let tokens = try await GoogleSignIn.identity(client: google)
                        return try await server.signIn(googleIDToken: tokens.idToken, accessToken: tokens.accessToken)
                    } }
                } label: {
                    Label("Continue with Google", systemImage: "person.crop.circle").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).controlSize(.large)
                .disabled(working)
                Text("Opens Google in your browser. Blink gets only your name and email.").font(.caption).foregroundStyle(.secondary)
                Divider().padding(.vertical, 4)
            }
            TextField("Email", text: $address, prompt: Text("you@example.com"))
                .textContentType(.emailAddress)
                .onSubmit(sendCode)
                .disabled(working)
            if codeSent {
                TextField("Code", text: $code, prompt: Text("6-digit code from the email"))
                    .textContentType(.oneTimeCode)
                    .focused($codeFocused)
                    .onSubmit(verify)
                HStack {
                    Button("Sign In", action: verify)
                        .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                        .disabled(working || code.filter(\.isNumber).count < 6)
                    Button("Send a New Code", action: sendCode).buttonStyle(.borderless).disabled(working)
                }
            } else {
                Button("Email Me a Code", action: sendCode)
                    .keyboardShortcut(.defaultAction)
                    .disabled(working || !address.contains("@"))
            }
        }
    }

    private func sendCode() {
        guard address.contains("@") else { return }
        run {
            guard let server = model.server else { return nil }
            do {
                try await server.sendCode(to: address)
                codeSent = true
                codeFocused = true
                return nil
            } catch {
                return "Couldn't send the code. Check the address and try again in a minute."
            }
        }
    }

    private func verify() {
        run { await model.cloudSignIn { try await $0.signIn(email: address, code: code) } }
    }

    private func run(_ work: @escaping () async -> String?) {
        working = true
        problem = nil
        Task {
            problem = await work()
            working = false
        }
    }
}

/// The value moment: connect Apple and Google calendars on one screen and see your real next meeting, the way Blink
/// will bring it up in the notch.
private struct CalendarStep: View {
    static var googleAvailable: Bool { GoogleSignIn.client != nil && !AppModel.isNotchEdition } // Google goes through the server
    @Environment(AppModel.self) private var model
    let next: () -> Void
    @State private var asking = false
    @State private var connecting = false
    @State private var problem: String?

    var body: some View {
        StepCard(title: "Your calendars", subtitle: "Blink brings up each meeting in the notch 10 minutes before it starts.") {
            VStack(spacing: 0) {
                row(symbol: "calendar", title: "Apple Calendar", detail: appleDetail, connected: model.calendarAccess == .granted) {
                    if model.calendarAccess == .notAsked {
                        Button {
                            asking = true
                            Task { await model.connectCalendar(); asking = false }
                        } label: {
                            if asking { ProgressView().controlSize(.small).accessibilityLabel("Asking for Calendar access") } else { Text("Allow") }
                        }
                        .buttonStyle(.borderedProminent).buttonBorderShape(.capsule).pointerStyle(.link)
                    }
                }
                if Self.googleAvailable {
                    Divider().overlay(.white.opacity(0.08)).padding(.vertical, 14)
                    row(symbol: "globe", title: "Google Calendar",
                        detail: model.googleAccount ?? "Your Google calendars, and /meet books Google Meet calls.",
                        connected: model.googleAccount != nil) {
                        Button {
                            connecting = true
                            problem = nil
                            Task { problem = await model.connectGoogleOneClick(); connecting = false }
                        } label: {
                            if connecting { ProgressView().controlSize(.small).accessibilityLabel("Connecting Google") } else { Text("Connect") }
                        }
                        .buttonStyle(.borderedProminent).buttonBorderShape(.capsule).pointerStyle(.link)
                        .disabled(connecting)
                    }
                }
            }
            .blinkTile()
            if let problem {
                Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.callout)
            }
            if model.calendarAccess == .granted || model.googleAccount != nil,
               let meeting = DocsShot.sample(model.agenda.events.first(where: { $0.end > .now })) {
                // The first real "aha": the meeting Blink will tap you about.
                HStack(spacing: 14) {
                    BlinkEyes(mood: .headsUp).frame(width: 54, height: 24)
                        .padding(.horizontal, 12).padding(.vertical, 10)
                        .background(.black, in: .capsule).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(meeting.title).font(.headline).lineLimit(1)
                        Text("Next up, \(meeting.start.formatted(.dateTime.weekday(.wide).hour().minute()))")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .blinkTile()
                .transition(.opacity)
            }
            Button("Continue", action: next)
                .buttonStyle(.pill)
                .keyboardShortcut(.defaultAction)
                .padding(.top, 6)
            Text("Google opens in your browser and Blink asks only for your calendar. Change either later in Settings.")
                .font(.footnote).foregroundStyle(.tertiary).multilineTextAlignment(.center)
        }
        .task { await model.loadGoogle() }
    }

    private var appleDetail: String {
        switch model.calendarAccess {
        case .granted: "Calendars and reminders on this Mac."
        case .denied: "Off. Turn it on in System Settings › Privacy & Security › Calendars."
        case .notAsked: "Calendars and reminders on this Mac."
        }
    }

    private func row(symbol: String, title: String, detail: String, connected: Bool,
                     @ViewBuilder action: () -> some View) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.title2).frame(width: 32).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 8)
            if connected {
                Label("Connected", systemImage: "checkmark.circle.fill")
                    .labelStyle(.iconOnly).font(.title2).foregroundStyle(.green)
                    .accessibilityLabel("\(title) connected")
            } else {
                action()
            }
        }
        .accessibilityElement(children: .contain)
    }
}

/// The person's own Groq key (ADR-0006 §5): Blink never spends Pexilim's AI. Skipping keeps Apple's on-device AI.
private struct AIStep: View {
    static let guide = URL(string: "https://blinkk.app/docs/groq")!
    @Environment(AppModel.self) private var model
    let next: () -> Void
    @State private var key = ""
    @State private var saving = false
    @State private var problem: String?

    private var trimmed: String { key.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        StepCard(title: "Your AI", subtitle: "Blink's smarter AI runs on your own free Groq key, so you never pay us for it.") {
            if model.keyStatus?["groq"] == "ok" {
                Label("Your Groq key works.", systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.title3)
                Button("Continue", action: next).buttonStyle(.pill).keyboardShortcut(.defaultAction)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    SecureField("Groq key", text: $key, prompt: Text("Paste your key, gsk_…"))
                        .textFieldStyle(.plain)
                        .font(.title3)
                        .onSubmit(save)
                        .disabled(saving)
                    Divider().overlay(.white.opacity(0.12))
                    Link("How to get a free key (2 minutes) ›", destination: Self.guide).font(.callout)
                }
                .blinkTile()
                if let problem {
                    Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.callout)
                }
                Button(action: save) {
                    if saving { ProgressView().controlSize(.small).tint(.white).accessibilityLabel("Saving") } else { Text("Save Key") }
                }
                .buttonStyle(.pill)
                .keyboardShortcut(.defaultAction)
                .disabled(saving || trimmed.isEmpty)
                .padding(.top, 6)
                Button("Skip for now", action: next).buttonStyle(.quiet).disabled(saving)
                Text(OnDeviceChat.problem == nil
                     ? "Without a key, Blink uses Apple's free AI on this Mac. Add one any time in Settings › Connections."
                     : "Chat needs a key on this Mac. Add one any time in Settings › Connections.")
                    .font(.footnote).foregroundStyle(.tertiary).multilineTextAlignment(.center)
            }
        }
        .task { if model.keyStatus == nil { await model.loadKeyStatus() } }
    }

    private func save() {
        let value = trimmed
        guard !value.isEmpty, let server = model.server else { return }
        saving = true
        problem = nil
        Task {
            defer { saving = false }
            do { try await server.saveKey("GROQ_API_KEY", value: value, personal: model.onCloud) } catch {
                problem = "Couldn't save the key. Check your connection and try again."
                return
            }
            await model.loadKeyStatus()
            if model.keyStatus?["groq"] == "rejected" {
                problem = "Groq didn't accept that key. Copy it again from console.groq.com and paste it here."
            } else {
                key = ""
                next()
            }
        }
    }
}

/// The last step: one choice (open at login), then Blink.
private struct AboutStep: View {
    @Environment(AppModel.self) private var model
    let finish: () -> Void
    @State private var openAtLogin = true

    var body: some View {
        VStack(spacing: 28) {
            HeroEyes(mood: .celebrate, size: 0.9)
            StepCard(title: "You're all set", subtitle: "Your day is waiting in the notch. Habits and the rest come later, from Today.") {
                #if os(macOS)
                Toggle("Open Blink when I log in, so my day is ready on the first unlock", isOn: $openAtLogin)
                    .toggleStyle(.switch)
                    .blinkTile()
                #endif
                Button {
                    if openAtLogin { LoginItem.set(true) }
                    finish()
                } label: {
                    if model.refreshing { ProgressView().controlSize(.small).tint(.white).accessibilityLabel("Loading") } else { Text("Open Blink") }
                }
                .buttonStyle(.pill)
                .keyboardShortcut(.defaultAction)
                .disabled(model.refreshing)
                .padding(.top, 6)
            }
        }
        // Load this account first (keys, AI status) so Blink opens on what's really set up.
        .task { await model.refresh() }
    }
}

// MARK: Blink for Users (notch edition)

/// The notch edition's first run, in the same black window as Blink's: welcome, Sign in with Apple (starts the trial),
/// calendars, the Groq key, the shortcuts, then the tour. Nothing else of Blink shows until it's done.
struct UserOnboarding: View {
    @Environment(AppModel.self) private var model
    @AppStorage("user.onboarding.welcomed") private var welcomed = false
    @AppStorage("user.onboarding.calendarSeen") private var calendarSeen = false
    @AppStorage("user.onboarding.aiSeen") private var aiSeen = false
    @AppStorage("user.onboarding.shortcutsSeen") private var shortcutsSeen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Closes the window and starts the tour.
    let finish: () -> Void

    enum Step: CaseIterable { case welcome, account, calendar, ai, shortcuts, done }

    private var step: Step {
        !welcomed ? .welcome : model.needsAccount ? .account : !calendarSeen ? .calendar : !aiSeen ? .ai : !shortcutsSeen ? .shortcuts : .done
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 22) {
                Group {
                    switch step {
                    case .welcome: WelcomeStep { welcomed = true }
                    case .account:
                        VStack(spacing: 28) {
                            HeroEyes(size: 0.8)
                            StepCard(title: "Start your 7-day trial", subtitle: "Every part of Blink, free for 7 days. No card.") {
                                CloudSignIn()
                                Text("Your notes, tasks and habits stay on this Mac.").font(.footnote).foregroundStyle(.tertiary)
                            }
                        }
                    case .calendar: CalendarStep { calendarSeen = true }
                    case .ai: UserAIStep { aiSeen = true }
                    case .shortcuts: ShortcutsStep { shortcutsSeen = true }
                    case .done:
                        VStack(spacing: 28) {
                            HeroEyes(mood: .celebrate, size: 0.9)
                            StepCard(title: "You're all set", subtitle: "Blink lives in the notch. Click the eyes any time.") {
                                Button("Continue", action: finish)
                                    .buttonStyle(.pill)
                                    .keyboardShortcut(.defaultAction)
                            }
                        }
                    }
                }
                .frame(maxWidth: 520)
                .transition(reduceMotion ? .opacity : .asymmetric(insertion: .offset(y: 16).combined(with: .opacity), removal: .opacity))
                if step != .welcome {
                    let shown = Step.allCases.filter { $0 != .welcome }
                    StepDots(current: (shown.firstIndex(of: step) ?? 0) + 1, count: shown.count).padding(.top, 8)
                }
            }
            .padding(40)
            .animation(reduceMotion ? .easeInOut(duration: 0.2) : Tokens.Motion.content.animation, value: step)
        }
        .environment(\.colorScheme, .dark)
        .foregroundStyle(.white)
    }
}

/// The Groq key, kept in this Mac's Keychain (the notch edition has no server to hold it).
private struct UserAIStep: View {
    let next: () -> Void
    @State private var key = ""
    @State private var problem: String?
    private var trimmed: String { key.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        StepCard(title: "Your AI", subtitle: "Blink's smarter AI runs on your own free Groq key, so you never pay us for it.") {
            if GroqKey.current != nil {
                Label("Your Groq key is saved.", systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.title3)
                Button("Continue", action: next).buttonStyle(.pill).keyboardShortcut(.defaultAction)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    SecureField("Groq key", text: $key, prompt: Text("Paste your key, gsk_…"))
                        .textFieldStyle(.plain)
                        .font(.title3)
                        .onSubmit(save)
                    Divider().overlay(.white.opacity(0.12))
                    Link("How to get a free key (2 minutes) ›", destination: AIStep.guide).font(.callout)
                }
                .blinkTile()
                if let problem {
                    Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.callout)
                }
                Button("Save Key", action: save)
                    .buttonStyle(.pill)
                    .keyboardShortcut(.defaultAction)
                    .disabled(trimmed.isEmpty)
                    .padding(.top, 6)
                Button("Skip for now", action: next).buttonStyle(.quiet)
                Text("Without a key, Blink uses Apple's free AI on this Mac. Add one any time in Settings › AI.")
                    .font(.footnote).foregroundStyle(.tertiary).multilineTextAlignment(.center)
            }
        }
    }

    private func save() {
        guard GroqKey.isValid(trimmed) else {
            problem = "That doesn't look like a Groq key. It starts with gsk_. Copy it again from console.groq.com."
            return
        }
        do { try GroqKey.save(trimmed); key = ""; next() } catch {
            problem = "Couldn't save the key on this Mac. Try again."
        }
    }
}

/// The few shortcuts worth knowing on day one, with the keys as they're set now.
private struct ShortcutsStep: View {
    let next: () -> Void
    private let shown: [(BlinkShortcut, String)] = [
        (.ask, "Ask Blink anything, from any app"),
        (.clipboard, "Open Pocket: everything you copied or dropped"),
        (.search, "Find any note, task or reminder"),
        (.dictate, "Dictate into any app"),
    ]

    var body: some View {
        StepCard(title: "Your shortcuts", subtitle: "Blink is always one key away. Change them in Settings › Shortcuts.") {
            VStack(spacing: 0) {
                ForEach(Array(shown.enumerated()), id: \.offset) { index, item in
                    if index > 0 { Divider().overlay(.white.opacity(0.08)).padding(.vertical, 12) }
                    HStack {
                        Text(item.1).font(.title3)
                        Spacer(minLength: 16)
                        Text(item.0.combo?.label ?? "Off")
                            .font(.title3.monospaced().weight(.medium))
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(.white.opacity(0.1), in: .rect(cornerRadius: 8, style: .continuous))
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .blinkTile()
            Button("Continue", action: next)
                .buttonStyle(.pill)
                .keyboardShortcut(.defaultAction)
                .padding(.top, 6)
        }
    }
}

/// Screenshots for the setup guide on blinkk.app/docs: launched with `-docs.step server` (and `-onboarding.done NO`),
/// a Debug build shows that setup step whatever the real state, with a sample meeting instead of the owner's own.
/// Launch arguments are never saved; release builds ignore all of it.
enum DocsShot {
    #if DEBUG
    static var step: String? { UserDefaults.standard.string(forKey: "docs.step") }
    #else
    static var step: String? { nil }
    #endif

    /// The owner's real meeting, or a made-up one while taking screenshots.
    static func sample(_ real: AgendaEvent?) -> AgendaEvent? {
        guard step != nil else { return real }
        let start = Calendar.current.date(bySettingHour: 10, minute: 30, second: 0, of: .now.addingTimeInterval(86_400)) ?? .now
        return AgendaEvent(extID: "docs", title: "Design review with Sam", start: start, end: start.addingTimeInterval(1800))
    }
}
