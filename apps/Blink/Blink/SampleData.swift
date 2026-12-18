// © Pexilim
#if DEBUG && os(macOS)
import AppKit
import BlinkKit

/// Made-up content for looking at the notch edition's screens (Debug only, never saved):
/// `open "Blink for Users.app" --args -BlinkSample full|long|empty`.
enum SampleData {
    static var set: String? { UserDefaults.standard.string(forKey: "BlinkSample") }

    private static func day(_ offset: Int, hour: Int = 9) -> Date {
        let base = Calendar.current.date(byAdding: .day, value: offset, to: .now) ?? .now
        return Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: base) ?? base
    }

    static func items(_ set: String) -> [BlinkItem] {
        switch set {
        case "full":
            return [
                BlinkItem(id: "t1", type: .task, title: "Send the invoice to Studio North", dueAt: day(0, hour: 17)),
                BlinkItem(id: "t2", type: .task, title: "Call mum", dueAt: day(-1, hour: 18)),
                BlinkItem(id: "t3", type: .task, title: "Book the dentist", dueAt: day(2, hour: 10)),
                BlinkItem(id: "t4", type: .task, title: "Pick up the dry cleaning"),
                BlinkItem(id: "t5", type: .task, title: "Renew the domain", status: .done),
                BlinkItem(id: "n1", type: .note, title: "Gift ideas", body: "Ceramic mug, the blue one\nRunning socks"),
                BlinkItem(id: "n2", type: .note, title: "Wi-Fi at the studio", body: "Network: North-5G"),
                BlinkItem(id: "n3", type: .note, title: "Podcast to try", body: "The one about sleep and focus"),
            ]
        case "long":
            let long = "Prepare the quarterly review deck with the numbers from finance, the hiring plan, and the three customer stories we promised"
            var items = [BlinkItem(id: "t0", type: .task, title: long, dueAt: day(-3, hour: 8)),
                         BlinkItem(id: "n0", type: .note, title: "A note with a very long title that keeps going well past the edge of the notch",
                                   body: String(repeating: "Lots of text in this note. ", count: 40))]
            for i in 1...24 { items.append(BlinkItem(id: "t\(i)", type: .task, title: "Task number \(i) on a busy day", dueAt: i % 3 == 0 ? day(i % 5) : nil)) }
            for i in 1...12 { items.append(BlinkItem(id: "n\(i)", type: .note, title: "Note \(i)", body: "Body of note \(i)")) }
            return items
        default:
            return []
        }
    }

    static func habits(_ set: String) -> (habits: [Habit], answers: [String: [String: HabitAnswer]]) {
        let created = day(-20)
        switch set {
        case "full":
            let habits = [Habit(id: "h1", name: "Drink water", createdAt: created),
                          Habit(id: "h2", name: "Read 20 pages", createdAt: created),
                          Habit(id: "h3", name: "Walk after lunch", createdAt: created),
                          Habit(id: "h4", name: "Stretch", createdAt: created)]
            var answers: [String: [String: HabitAnswer]] = [:]
            for back in 1...20 { // a mostly kept run, with a skip and a not-today
                let key = HabitDay.key(day(-back))
                answers["h1", default: [:]][key] = .done
                answers["h2", default: [:]][key] = back == 4 ? .skipped : .done
                answers["h3", default: [:]][key] = back % 5 == 0 ? .notToday : .done
            }
            answers["h1", default: [:]][HabitDay.key(.now)] = .done
            answers["h3", default: [:]][HabitDay.key(.now)] = .notToday
            return (habits, answers)
        case "long":
            let habits = (1...9).map { Habit(id: "h\($0)", name: $0 == 1 ? "Meditate for ten minutes before opening any email or messages in the morning" : "Habit \($0)", createdAt: created) }
            return (habits, [:])
        default:
            return ([], [:])
        }
    }

    static func pocket(_ set: String) -> [ClipItem] {
        func swatch(_ color: NSColor) -> Data? {
            let image = NSImage(size: NSSize(width: 160, height: 120), flipped: false) { rect in color.setFill(); rect.fill(); return true }
            guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return nil }
            return rep.representation(using: .png, properties: [:])
        }
        switch set {
        case "full":
            return [
                ClipItem(kind: .image, text: "Screenshot", image: swatch(.systemTeal)),
                .text("Meet at 4 in the lobby, bring the badge"),
                ClipItem(kind: .link, text: "https://blinkk.app/docs"),
                ClipItem(kind: .file, text: "Invoice-December.pdf", files: ["/System/Library/CoreServices/Finder.app"]),
                ClipItem(kind: .image, text: "Moodboard", image: swatch(.systemPink)),
                .text("North-5G / bluebird42"),
            ]
        case "long":
            return (1...30).map { i in
                i % 4 == 0 ? ClipItem(kind: .image, text: "Image \(i)", image: swatch(i % 8 == 0 ? .systemOrange : .systemIndigo))
                           : .text(i == 1 ? String(repeating: "A very long piece of copied text that goes on and on. ", count: 20) : "Copied text \(i)")
            }
        default:
            return []
        }
    }

    /// A track for the Music widget, in full and long.
    static var nowPlaying: NowPlaying? {
        guard set == "full" || set == "long" else { return nil }
        return NowPlaying(player: "Music", bundleID: "com.apple.Music",
                          title: set == "long" ? "A very long song title that goes on and on past the edge" : "Weightless",
                          artist: "Marconi Union", position: 116, duration: 308, playing: true)
    }

    /// A meeting in 25 minutes, in full and long.
    static var agenda: Agenda {
        guard set == "full" || set == "long" else { return .empty }
        let start = Date.now.addingTimeInterval(25 * 60)
        return Agenda(events: [AgendaEvent(extID: "s1", source: "google", title: "Design review", start: start, end: start + 1800,
                                           url: URL(string: "https://meet.google.com/abc-defg-hij"), attendees: ["Sara", "Max"])],
                      reminders: [])
    }
}
#endif
