// © Pexilim
@testable import Blink
import Testing

struct NotchWidgetTests {
    @Test func readsTheShownWidgetsInOrder() {
        #expect(NotchWidget.shown("music,meeting,nonsense,music") == [.music, .meeting]) // unknown and repeated names dropped
        #expect(NotchWidget.shown(NotchWidget.defaultRaw) == NotchWidget.allCases)
    }

    @Test func pairsTwoSmallWidgetsInARow() {
        #expect(NotchWidget.rows([.meeting, .todo, .reminder, .habits]) == [[.meeting], [.todo, .reminder], [.habits]])
        #expect(NotchWidget.rows([.todo, .habits, .reminder]) == [[.todo], [.habits], [.reminder]]) // a lone small one takes the row
    }

    @Test func readsWhatAPlayerSays() {
        let music = NowPlaying.parse("Weightless\nMarconi Union\n116,5\n308\ntrue", player: "Music", bundleID: "com.apple.Music")
        #expect(music?.position == 116.5) // a German Mac's decimal comma
        #expect(music?.playing == true)
        let spotify = NowPlaying.parse("Song\nArtist\n10\n200000\nfalse", player: "Spotify", bundleID: "com.spotify.client")
        #expect(spotify?.duration == 200) // Spotify counts milliseconds
        #expect(NowPlaying.parse("", player: "Music", bundleID: "com.apple.Music") == nil) // stopped
    }
}
