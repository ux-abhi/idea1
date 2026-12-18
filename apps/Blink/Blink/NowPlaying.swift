// © Pexilim
#if os(macOS)
import AppKit

/// What Music or Spotify is playing, read with AppleScript (the system's now-playing service is closed to other apps).
/// Only a player that is already open is asked, so Blink never launches one; macOS asks the user once per player.
struct NowPlaying: Equatable {
    var player: String
    var bundleID: String
    var title: String
    var artist: String
    var position: Double
    var duration: Double
    var playing: Bool

    private static let players = [("com.apple.Music", "Music"), ("com.spotify.client", "Spotify")]

    /// The first open player with a track, or nil (none open, stopped, or not allowed in Privacy › Automation).
    static func read() -> NowPlaying? {
        for (id, name) in players where !NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty {
            let script = """
            tell application id "\(id)"
                if player state is stopped then return ""
                set t to current track
                return (name of t) & linefeed & (artist of t) & linefeed & (player position as text) & linefeed & ((duration of t) as text) & linefeed & ((player state is playing) as text)
            end tell
            """
            guard let output = NSAppleScript(source: script)?.executeAndReturnError(nil).stringValue,
                  let track = parse(output, player: name, bundleID: id) else { continue }
            return track
        }
        return nil
    }

    /// "Title⏎Artist⏎position⏎duration⏎true". Spotify gives the duration in milliseconds, Music in seconds; a German Mac
    /// writes "1,5" for 1.5.
    static func parse(_ output: String, player: String, bundleID: String) -> NowPlaying? {
        let lines = output.components(separatedBy: "\n")
        guard lines.count >= 5, !lines[0].isEmpty else { return nil }
        let number = { (text: String) in Double(text.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)) ?? 0 }
        var duration = number(lines[3])
        if bundleID == "com.spotify.client" { duration /= 1000 }
        return NowPlaying(player: player, bundleID: bundleID, title: lines[0], artist: lines[1],
                          position: number(lines[2]), duration: duration, playing: lines[4].trimmingCharacters(in: .whitespaces) == "true")
    }

    /// "playpause", "previous track" or "next track", sent to the player that's playing.
    func send(_ command: String) {
        NSAppleScript(source: "tell application id \"\(bundleID)\" to \(command)")?.executeAndReturnError(nil)
    }
}
#endif
