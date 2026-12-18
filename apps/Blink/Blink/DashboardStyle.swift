// © Pexilim
#if os(macOS)
import BlinkKit
import SwiftUI

/// Shared look for every window page (DESIGN.md Look v3): soft canvas, big rounded title, rounded cards.

/// Every card in the window: a faint fill and a hairline edge, the same in light and dark, so pages read as one calm
/// surface instead of heavy blocks.
extension View {
    func cardSurface(radius: Double = Tokens.Radius.card) -> some View {
        background {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(Color.primary.opacity(0.035))
                .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
        }
    }
}

/// The page background: plain, so the one glow (the Today hero, a Space) is the only colour.
struct BlinkCanvas: View {
    var body: some View {
        Color(nsColor: .windowBackgroundColor).ignoresSafeArea()
    }
}

/// Black with one soft colour rising from the bottom edge, like light over a horizon: behind the Today hero and a
/// Space's header.
struct HorizonGlow: View {
    var tint: Color = .accentColor

    var body: some View {
        Color.black.overlay(
            EllipticalGradient(colors: [tint.opacity(0.75), tint.opacity(0.25), .clear], center: .bottom,
                               startRadiusFraction: 0, endRadiusFraction: 0.85)
        )
    }
}

/// The notch's pixel light at the size of a window: small blue squares rising from the bottom, dim, each twinkling on its
/// own beat while a slow wave of light drifts across, over a faint glow. 20 fps; still under Reduce Motion.
struct PixelGlow: View {
    var tint: Color = .blue
    /// How bright the brightest pixel gets (0–1): kept low so text on top stays easy to read.
    var strength: Double = 0.32
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let pitch: CGFloat = 10, dot: CGFloat = 6

    var body: some View {
        ZStack {
            Color.black
            EllipticalGradient(colors: [tint.opacity(0.22), tint.opacity(0.06), .clear], center: .bottom,
                               startRadiusFraction: 0, endRadiusFraction: 0.8)
            TimelineView(.animation(minimumInterval: 1 / 20, paused: reduceMotion)) { context in
                let t = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
                Canvas { gc, size in
                    let cols = Int(size.width / Self.pitch) + 1, rows = Int(size.height / Self.pitch) + 1
                    let inset = (Self.pitch - Self.dot) / 2
                    for row in 0..<rows {
                        let y = CGFloat(row) * Self.pitch
                        let dy = (size.height - y) / (size.height * 0.75)
                        guard dy < 1 else { continue } // only the lower three quarters light up
                        for col in 0..<cols {
                            let x = CGFloat(col) * Self.pitch
                            let dx = (x - size.width / 2) / (size.width * 0.6)
                            let falloff = max(0, 1 - (dx * dx + dy * dy).squareRoot())
                            guard falloff > 0.02 else { continue }
                            let seed = Double((col &* 73 &+ row &* 151 &+ col &* row &* 17) % 101) / 100
                            let twinkle = 0.5 + 0.5 * sin(t * (0.6 + seed) + seed * 2 * .pi)
                            // A broad band of light that drifts left to right every ~12 s.
                            let wave = 0.6 + 0.4 * sin(Double(x) / 140 - t * 0.5)
                            let alpha = falloff * falloff * (0.3 + 0.7 * twinkle) * wave * strength
                            guard alpha > 0.01 else { continue }
                            let rect = CGRect(x: x + inset, y: y + inset, width: Self.dot, height: Self.dot)
                            gc.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(tint.opacity(alpha)))
                        }
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A scrolling page: title and summary on top, cards below, on the canvas.
struct DashPage<Content: View>: View {
    let title: String
    let summary: String
    @ViewBuilder let content: Content

    init(_ title: String, summary: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.summary = summary
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.system(.largeTitle, design: .rounded).weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text(summary).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 4)
                .accessibilityElement(children: .combine)
                content
            }
            .padding(20)
            .frame(maxWidth: 820, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(BlinkCanvas())
    }
}

/// A rounded card with a title, and an optional link on the right.
struct DashCard<Content: View>: View {
    let title: String?
    var trailing: String?
    var action: (() -> Void)?
    @ViewBuilder let content: Content

    init(_ title: String? = nil, trailing: String? = nil, action: (() -> Void)? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.trailing = trailing
        self.action = action
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                HStack {
                    Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                    Spacer()
                    if let trailing, let action {
                        // A link-styled button, so it reads as something to click, not a label.
                        Button(trailing, action: action).buttonStyle(.link)
                    } else if let trailing {
                        Text(trailing).font(.callout).foregroundStyle(.secondary)
                    }
                }
            }
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }
}

/// A card that folds; whether it's open is remembered per key (Inbox and Content sections).
struct FoldingCard<Content: View>: View {
    let title: String
    let count: Int
    @AppStorage private var open: Bool
    @ViewBuilder let content: Content

    init(key: String, title: String, count: Int, openByDefault: Bool = true, @ViewBuilder content: () -> Content) {
        self.title = title
        self.count = count
        _open = AppStorage(wrappedValue: openByDefault, "open.\(key)")
        self.content = content()
    }

    var body: some View {
        DashCard {
            DisclosureGroup(isExpanded: $open) {
                content.padding(.top, 8)
            } label: {
                Text("\(title) · \(count)").font(.headline)
            }
        }
    }
}

/// A search field inside the page rather than in the window toolbar: toolbar search fields on several pages make
/// AppKit's toolbar insert the same item twice when pages switch, which crashes the app.
struct PageSearchField: View {
    let prompt: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
            TextField(prompt, text: $text).textFieldStyle(.plain)
            if !text.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { text = "" }
                    .labelStyle(.iconOnly).buttonStyle(.borderless).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(.quaternary.opacity(0.6), in: .capsule)
        .frame(maxWidth: 280)
    }
}

/// An empty card that says what will appear and how (§36.2), with an optional action.
struct EmptyCard: View {
    let symbol: String
    let title: String
    let message: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        DashCard {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: symbol).font(.title2).foregroundStyle(.secondary).frame(width: 30)
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(.headline)
                    Text(message).foregroundStyle(.secondary)
                    if let actionTitle, let action {
                        Button(actionTitle, action: action).buttonStyle(.borderedProminent).padding(.top, 4)
                    }
                }
            }
        }
    }
}

/// "Done: Call Sam · Undo" at the bottom of the window for a few seconds after something is ticked off (⌘Z works too).
struct UndoToast: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let chip = model.undoChip {
            HStack(spacing: 12) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityHidden(true)
                Text(chip.text).lineLimit(1)
                Button("Undo") {
                    // ⌘Z while typing belongs to the text: hand it to the field instead of bringing back the deletion.
                    if NSApp.keyWindow?.firstResponder is NSTextView, NSApp.currentEvent?.type == .keyDown {
                        NSApp.sendAction(Selector(("undo:")), to: nil, from: nil)
                    } else {
                        Task { await model.undo() }
                    }
                }
                .keyboardShortcut("z", modifiers: .command)
            }
            .padding(.leading, 16).padding(.trailing, 10).padding(.vertical, 8)
            .background(.regularMaterial, in: .capsule)
            .shadow(color: .black.opacity(0.15), radius: 10, y: 3)
            .padding(.bottom, 20)
            .id(chip.id)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .onAppear { AccessibilityNotification.Announcement("\(chip.text). Undo available.").post() }
        }
    }
}

/// Rows separated by thin dividers, for inside a card.
struct CardRows<Item: Identifiable, Row: View>: View {
    let items: [Item]
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                if index > 0 { Divider() }
                row(item).frame(maxWidth: .infinity, alignment: .leading) // rows start at the card's edge
            }
        }
    }
}
/// "Inbox 24": a filter or a choice as a pill; the chosen one is filled. Used on Mail and Tasks.
struct FilterPill: View {
    let title: String
    var count = 0
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(title)
                if count > 0 { Text("\(count)").monospacedDigit().opacity(0.6) }
            }
            .font(.callout.weight(.medium))
            .padding(.horizontal, 12).padding(.vertical, 6)
            .foregroundStyle(on ? Color(nsColor: .windowBackgroundColor) : .primary)
            .background(on ? AnyShapeStyle(Color.primary) : AnyShapeStyle(Color.primary.opacity(0.06)), in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title), \(count)")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A small coloured tag: "Important", "Reply", "Task", "Reminder".
struct Tag: View {
    let text: String
    let tint: Color
    var symbol: String?

    var body: some View {
        Label { Text(text) } icon: { if let symbol { Image(systemName: symbol) } }
            .font(.caption.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(tint.opacity(0.14), in: .capsule)
    }
}
#endif
