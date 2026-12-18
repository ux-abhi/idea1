// © Pexilim
#if os(macOS)
import AppKit

/// What Music or Spotify is playing, read with AppleScript (the system's now-playing service is closed to other apps).
/// Only a player that is already open is asked, so Blink never launches one; macOS asks the user once per player.
nonisolated struct NowPlaying: Equatable, Sendable {
    var player: String
    var bundleID: String
    var title: String
    var artist: String
    var position: Double
    var duration: Double
    var playing: Bool

    nonisolated private static let players = [("com.apple.Music", "Music"), ("com.spotify.client", "Spotify")]

    /// AppleScript waits on the player, and the first time on macOS's permission prompt, so it runs on its own queue,
    /// never the main thread (that froze the notch). One serial queue, since NSAppleScript isn't thread-safe.
    private static let queue = DispatchQueue(label: "blink.nowplaying")

    /// What the Music widget shows.
    enum State: Equatable, Sendable {
        /// Neither Music nor Spotify is open.
        case nothing
        /// A player is open with nothing playing.
        case idle(player: String, bundleID: String)
        /// macOS hasn't let Blink ask the player (Privacy & Security › Automation).
        case notAllowed(player: String)
        case track(NowPlaying)
    }

    static func current() async -> State {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: read()) }
        }
    }

    /// The first open player with a track wins; else the first open one's idle or not-allowed state.
    nonisolated private static func read() -> State {
        var fallback = State.nothing
        for (id, name) in players where !NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty {
            let script = """
            tell application id "\(id)"
                if player state is stopped then return ""
                set t to current track
                return (name of t) & linefeed & (artist of t) & linefeed & (player position as text) & linefeed & ((duration of t) as text) & linefeed & ((player state is playing) as text)
            end tell
            """
            var error: NSDictionary?
            let output = NSAppleScript(source: script)?.executeAndReturnError(&error).stringValue
            if let track = output.flatMap({ parse($0, player: name, bundleID: id) }) { return .track(track) }
            if fallback == .nothing {
                // -1743: the user said no, or hasn't been asked yet in a way that stuck.
                fallback = (error?[NSAppleScript.errorNumber] as? Int) == -1743 ? .notAllowed(player: name) : .idle(player: name, bundleID: id)
            }
        }
        return fallback
    }

    /// "Title⏎Artist⏎position⏎duration⏎true". Spotify gives the duration in milliseconds, Music in seconds; a German Mac
    /// writes "1,5" for 1.5.
    nonisolated static func parse(_ output: String, player: String, bundleID: String) -> NowPlaying? {
        let lines = output.components(separatedBy: "\n")
        guard lines.count >= 5, !lines[0].isEmpty else { return nil }
        let number = { (text: String) in Double(text.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)) ?? 0 }
        var duration = number(lines[3])
        if bundleID == "com.spotify.client" { duration /= 1000 }
        return NowPlaying(player: player, bundleID: bundleID, title: lines[0], artist: lines[1],
                          position: number(lines[2]), duration: duration, playing: lines[4].trimmingCharacters(in: .whitespaces) == "true")
    }

    /// "playpause", "play", "previous track" or "next track", sent to that player.
    static func send(_ command: String, to bundleID: String) async {
        let source = "tell application id \"\(bundleID)\" to \(command)"
        await withCheckedContinuation { continuation in
            queue.async {
                NSAppleScript(source: source)?.executeAndReturnError(nil)
                continuation.resume()
            }
        }
    }
}
#endif
