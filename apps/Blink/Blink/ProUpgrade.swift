// © Pexilim
#if os(macOS)
import SwiftUI

/// "Upgrade to Pro" for Blink Free on Blink Cloud. Until payment exists it asks for early access: the signed-in email
/// joins the site's waitlist (tagged as Pro), which sends its own confirmation email.
struct UpgradeToProButton: View {
    @Environment(AppModel.self) private var model
    @State private var open = false

    var body: some View {
        if model.onCloud && !model.isPro {
            Button { open = true } label: {
                Label("Upgrade to Pro", systemImage: "sparkles")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .sheet(isPresented: $open) { ProEarlyAccessSheet() }
        }
    }
}

private struct ProEarlyAccessSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var sending = false
    @State private var joined = false
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Blink Pro").font(.system(.largeTitle, design: .rounded).weight(.semibold))
            Text("Everything in Blink Free, plus:").foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 10) {
                Label("Mail and Bulk Mail", systemImage: "envelope")
                Label("Spaces: boards, tables and your CRM", systemImage: "square.grid.2x2")
                Label("The AI agent and the Claude connector", systemImage: "sparkles")
                Label("More storage", systemImage: "externaldrive")
            }
            if joined {
                Label("You're on the early access list. Check \(model.email ?? "your email") to confirm.", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else {
                Text("Pro is opening to a few people first. Ask for an invite and we'll email you when your spot is ready.")
                    .foregroundStyle(.secondary)
            }
            if let problem { Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
            HStack {
                Spacer()
                Button(joined ? "Done" : "Not Now") { dismiss() }
                if !joined {
                    Button(sending ? "Sending…" : "Get Early Access") { Task { await join() } }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                        .disabled(sending || model.email == nil)
                }
            }
        }
        .padding(28)
        .frame(width: 440)
    }

    private func join() async {
        guard let email = model.email, let url = URL(string: "https://blinkk.app/api/waitlist") else { return }
        sending = true
        defer { sending = false }
        problem = nil
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // consent: pressing "Get Early Access" is the ask to be emailed; source tells Pro invites apart from the site's list.
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["email": email, "consent": true, "website": "", "source": "app-pro"])
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let ok = (response as? HTTPURLResponse)?.statusCode == 200
                && (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["ok"] as? Bool == true
            if ok { joined = true } else { problem = "Couldn't add you just now. Try again, or email hello@blinkk.app." }
        } catch {
            problem = "Can't reach blinkk.app. Check your connection."
        }
    }
}
#endif
