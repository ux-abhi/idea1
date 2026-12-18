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
/// again after that (FeedbackAsk). Picking an answer opens Send Feedback with it chosen.
struct FeedbackCard: View {
    @Environment(AppModel.self) private var model
    @AppStorage("feedback.daysUsed") private var daysUsed = 0
    @AppStorage("feedback.lastDay") private var lastDay = ""
    @AppStorage("feedback.timesShown") private var timesShown = 0
    @AppStorage("feedback.lastShown") private var lastShown = 0.0
    @State private var due = false

    var body: some View {
        // A zero-size anchor that always exists, so the day is counted even while no card shows (an empty Group never appears).
        Color.clear.frame(width: 0, height: 0).overlay(alignment: .bottomTrailing) {
            if due && model.onCloud {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("How's Blink so far?").font(.headline)
                        Spacer()
                        Button("Not Now", systemImage: "xmark") { asked() }
                            .labelStyle(.iconOnly).buttonStyle(.borderless).foregroundStyle(.secondary)
                            .help("Not now")
                    }
                    HStack(spacing: 8) {
                        ForEach(FeedbackSheet.ratings, id: \.value) { rating in
                            Button(rating.name) {
                                asked()
                                model.openFeedback(rating: rating.value)
                            }
                            .buttonStyle(.bordered).buttonBorderShape(.capsule)
                        }
                    }
                }
                .padding(14)
                .frame(width: 300)
                .background(.regularMaterial, in: .rect(cornerRadius: 14, style: .continuous))
                .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
                .padding(16)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .task { countToday() }
    }

    /// A day counts once, the first time the main window shows that day.
    private func countToday() {
        let today = Date.now.formatted(.iso8601.year().month().day())
        if lastDay != today { lastDay = today; daysUsed += 1 }
        due = FeedbackAsk.isDue(daysUsed: daysUsed, timesShown: timesShown,
                                lastShown: lastShown > 0 ? Date(timeIntervalSince1970: lastShown) : nil)
    }

    private func asked() {
        timesShown += 1
        lastShown = Date.now.timeIntervalSince1970
        withAnimation { due = false }
    }
}

/// Send Feedback: an optional rating and a few words. Only those, Blink's version and the macOS version are sent.
struct FeedbackSheet: View {
    static let ratings: [(value: Int, name: String)] = [(1, "Not great"), (2, "Okay"), (3, "Love it")]

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var rating: Int?
    @State private var message = ""
    @State private var sending = false
    @State private var problem: String?
    @FocusState private var writing: Bool

    private var prompt: String {
        switch rating {
        case 1: "What got in the way?"
        case 2: "What would make Blink better for you?"
        case 3: "What do you like most? What's missing?"
        default: "A bug, an idea, anything."
        }
    }

    private var canSend: Bool { rating != nil || !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Send Feedback").font(.title2.weight(.semibold))
            HStack(spacing: 8) {
                ForEach(Self.ratings, id: \.value) { item in
                    Button(item.name) { rating = rating == item.value ? nil : item.value }
                        .buttonStyle(.bordered).buttonBorderShape(.capsule)
                        .tint(rating == item.value ? .accentColor : nil)
                        .accessibilityAddTraits(rating == item.value ? .isSelected : [])
                }
            }
            TextField(prompt, text: $message, axis: .vertical)
                .lineLimit(5...10)
                .textFieldStyle(.roundedBorder)
                .focused($writing)
                .onChange(of: message) { if message.count > 2000 { message = String(message.prefix(2000)) } }
            Text("Sent with your Blink and macOS versions. Nothing else from your Mac.")
                .font(.footnote).foregroundStyle(.secondary)
            if let problem { Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.callout) }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(sending ? "Sending…" : "Send") { Task { await send() } }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(sending || !canSend)
            }
        }
        .padding(24)
        .frame(width: 440)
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
