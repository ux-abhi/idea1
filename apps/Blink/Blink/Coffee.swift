// © Pexilim
#if os(macOS)
import BlinkKit
import SwiftUI

/// "Enjoying Blink?" with a coffee link: Blink for Users is free, this only says thanks to those who want to give.
enum Coffee {
    /// The tip page. nil hides every coffee link until the page exists.
    static let url: URL? = URL(string: "https://buymeacoffee.com/uxabhi")
}

/// The card at the top of the notch's Today tab, when CoffeeAsk says so. Counts a day the first time Today shows.
struct CoffeeCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("coffee.daysUsed") private var daysUsed = 0
    @AppStorage("coffee.lastDay") private var lastDay = ""
    @AppStorage("coffee.timesShown") private var timesShown = 0
    @AppStorage("coffee.lastShown") private var lastShown = 0.0
    @AppStorage("coffee.gave") private var gave = false
    @State private var due = false

    var body: some View {
        // A VStack, not a Group: a Group with nothing in it has no view to run .task on, so the card never came.
        VStack(spacing: 0) {
            if due, let url = Coffee.url { card(url) }
        }
        .task { countToday() }
    }

    private func card(_ url: URL) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "cup.and.heat.waves.fill").font(.title2).foregroundStyle(.orange)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Enjoying Blink?").font(.headline)
                Text("Blink is free and made by one designer. If it makes your day easier, you can support it.")
                    .font(.caption).foregroundStyle(.white.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            Link("Support Blink", destination: url)
                .simultaneousGesture(TapGesture().onEnded { gave = true; close() })
                .font(.callout.weight(.semibold)).foregroundStyle(.black)
                .padding(.horizontal, 12).padding(.vertical, 5)
                .background(.white, in: .capsule)
            Button("Not Now", systemImage: "xmark") { close() }
                .labelStyle(.iconOnly).buttonStyle(PressStyle())
                .foregroundStyle(.white.opacity(0.5))
                .help("Not now")
        }
        .padding(12)
        .background(.white.opacity(0.08), in: .rect(cornerRadius: Tokens.Radius.tile, style: .continuous))
        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
        .accessibilityElement(children: .contain)
    }

    private func countToday() {
        #if DEBUG
        // To look at the card: shows it without counting a day or a showing.
        if ProcessInfo.processInfo.arguments.contains("-BlinkCoffee") { due = true; return }
        #endif
        let today = Date.now.formatted(.iso8601.year().month().day())
        if lastDay != today { lastDay = today; daysUsed += 1 }
        let isDue = CoffeeAsk.isDue(daysUsed: daysUsed, timesShown: timesShown,
                                    lastShown: lastShown > 0 ? Date(timeIntervalSince1970: lastShown) : nil, gave: gave)
        if isDue && !due { timesShown += 1; lastShown = Date.now.timeIntervalSince1970 } // shown counts once, on appearing
        due = isDue
    }

    private func close() { withAnimation(reduceMotion ? nil : .smooth) { due = false } }
}
#endif
