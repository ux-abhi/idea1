// © Pexilim
#if os(macOS)
import BlinkKit
import OSLog
import SwiftUI

extension AppModel {
    /// Help › Send Feedback…: the sheet on the main window (Settings, if open there, makes room for it).
    func openFeedback(rating: Int? = nil) {
        showWindow()
        feedbackRating = rating
        guard settingsInWindow else { feedbackOpen = true; return }
        // One sheet at a time: Settings slides away first.
        settingsInWindow = false
        Task { try? await Task.sleep(for: .milliseconds(450)); feedbackOpen = true }
    }

    /// Returns a sentence to show when it couldn't be sent.
    func sendFeedback(rating: Int?, message: String) async -> String? {
        guard let server else { return "Sign in to send feedback." }
        let info = Bundle.main.infoDictionary
        let app = "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
        let os = ProcessInfo.processInfo.operatingSystemVersion
        do {
            try await server.sendFeedback(rating: rating, message: message, appVersion: app,
                                          osVersion: "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)")
            return nil
        } catch {
            switch ServerProblem(error) {
            case .unreachable: return "Can't reach Blink Cloud. Check your connection."
            case .other(let text) where text.contains("too much feedback"):
                return "That's a lot of feedback for one day, thank you. Send more tomorrow, or email hello@blinkk.app."
            default:
                Logger(subsystem: "com.pexilim.blink", category: "feedback").error("feedback: \(String(describing: error), privacy: .public)")
                return "Couldn't send it just now. Try again, or email hello@blinkk.app."
            }
        }
    }
}

/// "How's Blink so far?" in the corner of the main window: after three days of use, once more two weeks later, never
/// again after that (FeedbackAsk). Clicking a star opens Send Feedback with that rating.
struct FeedbackCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("feedback.daysUsed") private var daysUsed = 0
    @AppStorage("feedback.lastDay") private var lastDay = ""
    @AppStorage("feedback.timesShown") private var timesShown = 0
    @AppStorage("feedback.lastShown") private var lastShown = 0.0
    @State private var due = false

    var body: some View {
        // A zero-size anchor that always exists, so the day is counted even while no card shows (an empty Group never appears).
        Color.clear.frame(width: 0, height: 0).overlay(alignment: .bottomTrailing) {
            if due && model.onCloud { card }
        }
        .task { countToday() }
    }

    private var card: some View {
        VStack(spacing: 12) {
            // Blink's eyes on their own bit of notch, as on the site.
            BlinkEyes(mood: .idle)
                .frame(width: 54, height: 24)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(.black, in: .rect(cornerRadius: 14, style: .continuous))
                .accessibilityHidden(true)
            VStack(spacing: 3) {
                Text("How's Blink so far?").font(.headline)
                Text("Your stars and a few words shape what we build next.")
                    .font(.callout).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            StarRating(rating: nil, size: 26) { stars in
                asked()
                model.openFeedback(rating: stars)
            }
        }
        .padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 20)
        .frame(width: 300)
        .background(.regularMaterial, in: .rect(cornerRadius: 20, style: .continuous))
        .overlay(alignment: .topTrailing) {
            Button("Not Now", systemImage: "xmark") { asked() }
                .labelStyle(.iconOnly).buttonStyle(.borderless).foregroundStyle(.secondary)
                .pointerStyle(.link)
                .padding(12)
                .help("Not now")
        }
        .shadow(color: .black.opacity(0.18), radius: 18, y: 6)
        .padding(20)
        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
    }

    /// A day counts once, the first time the main window shows that day.
    private func countToday() {
        let today = Date.now.formatted(.iso8601.year().month().day())
        if lastDay != today { lastDay = today; daysUsed += 1 }
        let isDue = FeedbackAsk.isDue(daysUsed: daysUsed, timesShown: timesShown,
                                      lastShown: lastShown > 0 ? Date(timeIntervalSince1970: lastShown) : nil)
        withAnimation(reduceMotion ? nil : .smooth.delay(1.5)) { due = isDue } // after the window settles, not with it
    }

    private func asked() {
        timesShown += 1
        lastShown = Date.now.timeIntervalSince1970
        withAnimation(reduceMotion ? nil : .smooth) { due = false }
    }
}

/// Five stars: hovering lights them up to the pointer, clicking picks. One adjustable element for VoiceOver.
struct StarRating: View {
    let rating: Int?
    var size: CGFloat = 22
    let pick: (Int) -> Void
    @State private var hovered: Int?

    var body: some View {
        HStack(spacing: size * 0.25) {
            ForEach(1...5, id: \.self) { star in
                let lit = star <= (hovered ?? rating ?? 0)
                Button { pick(star) } label: {
                    Image(systemName: lit ? "star.fill" : "star")
                        .font(.system(size: size))
                        .foregroundStyle(lit ? AnyShapeStyle(.yellow) : AnyShapeStyle(.tertiary))
                        .scaleEffect(hovered == star ? 1.15 : 1)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .pointerStyle(.link)
                .onHover { hovered = $0 ? star : (hovered == star ? nil : hovered) }
            }
        }
        .animation(.snappy(duration: 0.15), value: hovered)
        .accessibilityElement()
        .accessibilityLabel("Rating")
        .accessibilityValue(rating.map { "\($0) of 5 stars" } ?? "No rating")
        .accessibilityAdjustableAction { direction in
            let now = rating ?? 0
            switch direction {
            case .increment: pick(min(5, now + 1))
            case .decrement: pick(max(1, now - 1))
            @unknown default: break
            }
        }
    }
}

/// Send Feedback: an optional star rating and a few words. Only those, Blink's version and the macOS version are sent.
struct FeedbackSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var rating: Int?
    @State private var message = ""
    @State private var sending = false
    @State private var problem: String?
    @FocusState private var writing: Bool

    private var prompt: String {
        switch rating {
        case 1, 2: "What got in the way?"
        case 3: "What would make Blink better for you?"
        case 4, 5: "What do you like most? What's missing?"
        default: "A bug, an idea, anything."
        }
    }

    private var canSend: Bool { rating != nil || !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 6) {
                Text("Send Feedback").font(.title2.weight(.semibold))
                Text("Every note is read by the people who make Blink.").font(.callout).foregroundStyle(.secondary)
            }
            StarRating(rating: rating, size: 28) { rating = $0 }
            TextField(prompt, text: $message, axis: .vertical)
                .lineLimit(5...10)
                .textFieldStyle(.roundedBorder)
                .focused($writing)
                .onChange(of: message) { if message.count > 2000 { message = String(message.prefix(2000)) } }
            if let problem {
                Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.callout)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Text("Sent with your Blink and macOS versions only.").font(.footnote).foregroundStyle(.tertiary)
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(sending ? "Sending…" : "Send") { Task { await send() } }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(sending || !canSend)
            }
        }
        .padding(24)
        .frame(width: 460)
        .onAppear { writing = true }
    }

    private func send() async {
        sending = true
        defer { sending = false }
        problem = await model.sendFeedback(rating: rating, message: message)
        if problem == nil {
            model.announce("Thanks. Your feedback is on its way.")
            dismiss()
        }
    }
}
#endif
