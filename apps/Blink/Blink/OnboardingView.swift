// © Pexilim
import AuthenticationServices
import BlinkKit
import SwiftUI

/// First run (ARCHITECTURE §36.2, ADR-0006 §6): Welcome → Sign in with Apple (Blink Cloud) → Apple Calendar → Google
/// Calendar → Your AI (own Groq key, optional) → Almost ready. Builds without Blink Cloud, and "Use your own server
/// instead", add the Server step. The value moment is the owner's real next meeting, shown in the Calendar step and in
/// the notch 10 minutes before. Habits and the rest are set up later from Today's setup ring, where they're needed. This view replaces the app's root
/// until it's done, so nothing of the real app renders behind it.
struct OnboardingView: View {
    enum Step: Int, CaseIterable { case welcome, server, account, calendar, google, ai, about }

    @Environment(AppModel.self) private var model
    @AppStorage("onboarding.welcomed") private var welcomed = false
    @AppStorage("onboarding.done") private var done = false
    @AppStorage("onboarding.calendarSeen") private var calendarSeen = false
    @AppStorage("onboarding.googleSeen") private var googleSeen = false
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
        case .home: !calendarSeen ? .calendar : !googleSeen && GoogleStep.available ? .google : !aiSeen ? .ai : .about
        }
    }

    /// The steps the dots count: no Server step on Blink Cloud builds (unless the owner picked their own server).
    private var dots: [Step] {
        Step.allCases.filter { $0 == step || ($0 != .welcome && !($0 == .server && AppModel.cloud != nil) && !($0 == .google && !GoogleStep.available)) }
    }

    var body: some View {
        ZStack {
            BlinkCanvasLight()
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
                        case .google: GoogleStep { googleSeen = true }
                        case .ai: AIStep { aiSeen = true }
                        case .about: AboutStep { done = true; model.showShortcutTips() }
                        }
                    }
                    .frame(maxWidth: 520)
                    .transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
                    // Progress sits under the card, where the eye ends after reading the step.
                    if step != .welcome { StepDots(current: (dots.firstIndex(of: step) ?? 0) + 1, count: dots.count) }
                }
                .padding(32)
                .animation(.smooth, value: step)
            }
        }
    }
}

/// The soft canvas, for screens before the main window (the window's own BlinkCanvas is macOS-only).
private struct BlinkCanvasLight: View {
    var body: some View {
        LinearGradient(colors: [Color.accentColor.opacity(0.10), Color.clear], startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
    }
}

/// "Step 2 of 4" as dots.
private struct StepDots: View {
    let current: Int
    let count: Int

    var body: some View {
        HStack(spacing: 8) {
            ForEach(1...count, id: \.self) { i in
                Capsule().fill(i <= current ? Color.accentColor : Color.secondary.opacity(0.3))
                    .frame(width: i == current ? 22 : 8, height: 8)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(current) of \(count)")
    }
}

/// One step's frame: a title, a line under it, the content, and the main button.
private struct StepCard<Content: View>: View {
    let title: String
    let subtitle: String
    var centered = false
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: centered ? .center : .leading, spacing: 16) {
            VStack(alignment: centered ? .center : .leading, spacing: 6) {
                Text(title).font(.system(.largeTitle, design: .rounded).weight(.semibold))
                Text(subtitle).foregroundStyle(.secondary)
            }
            .multilineTextAlignment(centered ? .center : .leading)
            content
        }
        .frame(maxWidth: centered ? .infinity : nil)
        .padding(24)
        .background(.background, in: .rect(cornerRadius: 24, style: .continuous))
        .shadow(color: .black.opacity(0.06), radius: 20, y: 8)
    }
}

// MARK: Steps

private struct WelcomeStep: View {
    let next: () -> Void
    @State private var blink = 0

    var body: some View {
        VStack(spacing: 24) {
            BlinkEyes(mood: .morning, blinkTrigger: blink)
                .frame(width: 180, height: 80)
                .padding(.vertical, 18).padding(.horizontal, 28)
                .background(.black, in: .rect(cornerRadius: 28, style: .continuous))
                .accessibilityHidden(true)
                .task {
                    while !Task.isCancelled {
                        try? await Task.sleep(for: .seconds(3))
                        blink += 1
                    }
                }
            VStack(spacing: 8) {
                Text("Meet Blink").font(.system(size: 40, weight: .semibold, design: .rounded))
                Text("Your assistant in the notch.").font(.title3).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 14) {
                point("calendar.badge.clock", "Your day, in the notch", "Meetings, tasks and reminders, right when they matter.")
                point("lock.shield", "Your data stays yours",
                      AppModel.cloud == nil ? "Everything lives on your own server. Not even we can read it." : "Private to your account, and never sold.")
                point("hand.raised", "It asks before acting", "Nothing is sent or booked without your OK.")
            }
            .padding(20)
            .background(.background, in: .rect(cornerRadius: 20, style: .continuous))
            Button(action: next) {
                Text("Get Started").frame(maxWidth: 260).padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            Text(AppModel.cloud == nil ? "About 3 minutes once your server is ready" : "About 2 minutes").font(.caption).foregroundStyle(.secondary)
        }
    }

    private func point(_ symbol: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.title3).foregroundStyle(Color.accentColor).frame(width: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text).font(.callout).foregroundStyle(.secondary)
            }
        }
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
            StepCard(title: "Sign in to Blink", subtitle: "Your tasks, notes and habits sync through Blink Cloud.", centered: true) {
                Button {
                    Task { try? await model.connect(url: cloud.url, key: cloud.key) }
                } label: {
                    Label("Continue", systemImage: "cloud").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).controlSize(.large)
                Text("Next, sign in with Apple. Free, with your own AI key.")
                    .font(.caption).foregroundStyle(.secondary)
                // shortcut: own server kept for development only; remove the link before the public DMG.
                Button("Use your own server instead") { ownServer = true }
                    .buttonStyle(.borderless).font(.caption).foregroundStyle(.tertiary)
            }
        } else {
            ownServerCard
        }
    }

    private var ownServerCard: some View {
        StepCard(title: "Your own server",
                 subtitle: "Blink keeps your notes and tasks in your own private space online. Not even we can read them.") {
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
            VStack(spacing: 20) {
                BlinkEyes(mood: .morning, blinkTrigger: 0)
                    .frame(width: 120, height: 52)
                    .padding(.vertical, 12).padding(.horizontal, 20)
                    .background(.black, in: .rect(cornerRadius: 22, style: .continuous))
                    .accessibilityHidden(true)
                StepCard(title: "Sign in to Blink", subtitle: "New here? Signing in makes your account.", centered: true) {
                    CloudSignIn()
                    // shortcut: own server kept for development only; remove the link before the public DMG.
                    Button("Use your own server instead") { Task { await model.useDifferentServer() } }
                        .buttonStyle(.borderless).font(.caption).foregroundStyle(.tertiary)
                }
            }
        } else {
            ownServer
        }
    }

    private var ownServer: some View {
        StepCard(title: "Sign in", subtitle: "Sign in with the Supabase account that owns your server. Blink remembers it on this Mac.") {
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
    @Environment(\.colorScheme) private var colorScheme
    @State private var nonce = ""
    @State private var address = ""
    @State private var code = ""
    @State private var codeSent = false
    @State private var working = false
    @State private var problem: String?
    @FocusState private var codeFocused: Bool

    var body: some View {
        VStack(spacing: 10) {
            SignInWithAppleButton(.continue) { request in
                nonce = AppleNonce.make()
                request.requestedScopes = [.email]
                request.nonce = AppleNonce.hashed(nonce)
            } onCompletion: { result in
                finishApple(result)
            }
            .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
            .frame(maxWidth: .infinity).frame(height: 40)
            .clipShape(.capsule)
            .disabled(working)
            Text("Blink gets only your email, and you can hide it.").font(.caption).foregroundStyle(.secondary)
            if Self.otherWays { otherWaysToSignIn }
            if working { ProgressView().controlSize(.small) }
            if let problem {
                Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.callout)
            }
        }
    }

    private func finishApple(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .failure(let error):
            if (error as? ASAuthorizationError)?.code == .canceled { return } // closing Apple's sheet isn't a problem
            problem = "Sign in with Apple didn't finish. Try again."
        case .success(let authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let data = credential.identityToken, let token = String(data: data, encoding: .utf8) else {
                problem = "Apple didn't send a sign-in. Try again."
                return
            }
            let raw = nonce
            run { await model.cloudSignIn { try await $0.signIn(appleIDToken: token, nonce: raw) } }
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

/// The value moment: allow Calendar and see your real next meeting, the way Blink will bring it up in the notch.
private struct CalendarStep: View {
    @Environment(AppModel.self) private var model
    let next: () -> Void
    @State private var asking = false

    var body: some View {
        StepCard(title: "See your day", subtitle: "Blink reads your calendars on this device to bring up each meeting 10 minutes before it starts.") {
            switch model.calendarAccess {
            case .granted:
                if let meeting = DocsShot.sample(model.agenda.events.first(where: { $0.end > .now })) {
                    HStack(spacing: 14) {
                        BlinkEyes(mood: .headsUp).frame(width: 64, height: 28)
                            .padding(10).background(.black, in: .capsule).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(meeting.title).font(.headline).lineLimit(1)
                            Text(meeting.start.formatted(.dateTime.weekday(.wide).hour().minute()))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.accentColor.opacity(0.1), in: .rect(cornerRadius: 16))
                    Label("That's your next meeting. Blink will tap you in the notch 10 minutes before it.", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green).font(.callout)
                } else {
                    Label("No meetings in the next two weeks. Blink will bring them up as they come.", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green).font(.callout)
                }
                Button("Continue", action: next).buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            case .denied:
                Label("Calendar access is off. You can turn it on later in Settings › Calendar.", systemImage: "calendar.badge.exclamationmark")
                    .foregroundStyle(.orange)
                Button("Continue", action: next).buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            case .notAsked:
                HStack {
                    Button {
                        asking = true
                        Task { await model.connectCalendar(); asking = false }
                    } label: {
                        if asking { ProgressView().controlSize(.small).accessibilityLabel("Asking for Calendar access") } else { Label("Allow Calendar", systemImage: "calendar") }
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    Button("Not Now", action: next)
                }
            }
        }
    }
}

/// Google Calendar next to the Apple calendars (optional): the same one-click connect as Settings › Connections.
private struct GoogleStep: View {
    static var available: Bool { GoogleSignIn.client != nil }
    @Environment(AppModel.self) private var model
    let next: () -> Void
    @State private var connecting = false
    @State private var problem: String?

    var body: some View {
        StepCard(title: "Add Google Calendar",
                 subtitle: "Use Google Calendar too? Blink shows it with your Apple calendars in one place, and /meet books Google Meet calls.") {
            if let account = model.googleAccount {
                Label("Connected as \(account).", systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.callout)
                Button("Continue", action: next).buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            } else {
                HStack {
                    Button {
                        connecting = true
                        problem = nil
                        Task { problem = await model.connectGoogleOneClick(); connecting = false }
                    } label: {
                        if connecting { ProgressView().controlSize(.small).accessibilityLabel("Connecting Google") }
                        else { Label("Connect Google", systemImage: "calendar.badge.plus") }
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(connecting)
                    Button("Not Now", action: next)
                }
                Text("Opens Google in your browser. Blink asks only for your calendar. You can connect it later in Settings › Connections.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let problem {
                Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.callout)
            }
        }
        .task { await model.loadGoogle() }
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
                Label("Your Groq key works.", systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.callout)
                Button("Continue", action: next).buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            } else {
                SecureField("Groq key", text: $key, prompt: Text("gsk_…"))
                    .onSubmit(save)
                    .disabled(saving)
                Link("How to get a free key (2 minutes)", destination: Self.guide).font(.callout)
                Text(OnDeviceChat.problem == nil
                     ? "Skip it and Blink uses Apple's free AI on this Mac. Add a key any time in Settings › Connections."
                     : "Skip it for now. Chat needs a key on this Mac. Add one any time in Settings › Connections.")
                    .font(.caption).foregroundStyle(.secondary)
                if let problem {
                    Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.callout)
                }
                HStack {
                    Spacer()
                    Button("Skip", action: next).disabled(saving)
                    Button(action: save) {
                        if saving { ProgressView().controlSize(.small).accessibilityLabel("Saving") } else { Text("Save Key") }
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(saving || trimmed.isEmpty)
                }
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

/// The few things that make Blink yours from day one; all optional, all changeable later.
private struct AboutStep: View {
    @Environment(AppModel.self) private var model
    let finish: () -> Void
    @State private var openAtLogin = true

    var body: some View {
        StepCard(title: "Almost ready", subtitle: "You can change all of this later in Settings.") {
            #if os(macOS)
            Toggle("Open Blink when I log in, so my day is ready on the first unlock", isOn: $openAtLogin)
            #endif
            Text("Habits and the rest come later: Today shows what's left to set up.")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Skip") { if openAtLogin { LoginItem.set(true) }; finish() }
                Button {
                    if openAtLogin { LoginItem.set(true) }
                    finish()
                } label: {
                    if model.refreshing { ProgressView().controlSize(.small).accessibilityLabel("Loading") } else { Text("Open Blink") }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(model.refreshing)
            }
        }
        // Load this account first (keys, AI status) so the step shows what's really set up.
        .task { await model.refresh() }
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
