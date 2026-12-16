// © Pexilim
#if os(macOS)
import SwiftUI

/// "Upgrade to Pro" for Blink Free on Blink Cloud. Until payment exists it asks for early access: the signed-in email
/// joins the site's waitlist (tagged as Pro), which sends its own confirmation email.
struct UpgradeToProButton: View {
    /// In the sidebar it's a small card that also names the current plan; in Settings just the button.
    var card = false
    @Environment(AppModel.self) private var model
    @State private var open = false

    var body: some View {
        if model.onCloud && !model.isPro {
            Group {
                if card {
                    // The whole card is the button: plan on the left, a quiet "Upgrade" on the right.
                    Button { open = true } label: {
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Current plan").font(.caption2).foregroundStyle(.secondary)
                                Text("Blink Free").font(.callout.weight(.semibold))
                            }
                            Spacer(minLength: 4)
                            Text("Upgrade")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(Color.accentColor, in: .capsule)
                        }
                        .padding(.horizontal, 10).padding(.vertical, 8)
                        .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 10, style: .continuous))
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .help("See what Blink Pro adds")
                    .accessibilityLabel("Current plan: Blink Free. Upgrade to Pro")
                } else {
                    button
                }
            }
            .sheet(isPresented: $open) { ProEarlyAccessSheet() }
        }
    }

    private var button: some View {
        Button { open = true } label: {
            Label("Upgrade to Pro", systemImage: "sparkles").frame(maxWidth: card ? .infinity : nil)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(card ? .regular : .small)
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
            VStack(alignment: .leading, spacing: 12) {
                perk("envelope", "Mail", "Your inboxes sorted in the notch, with replies drafted for your OK.")
                perk("paperplane", "Bulk Mail", "Personal emails to a list, each one written for its person.")
                perk("square.grid.2x2", "Spaces", "Boards and tables for clients, projects and your CRM.")
                perk("sparkles", "The AI agent", "Blink adds tasks, books meetings and drafts replies, and asks first.")
                perk("bubble.left.and.text.bubble.right", "Claude connector", "Ask Claude about your day, or tell it to add tasks and contacts.")
                perk("externaldrive", "More storage", "Room for your notes, Spaces and mail.")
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

    private func perk(_ symbol: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.title3).foregroundStyle(Color.accentColor).frame(width: 26).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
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
