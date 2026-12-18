// © Pexilim
@testable import Blink
import Testing

struct NotchWidgetTests {
    @Test func readsTheShownWidgetsInOrder() {
        #expect(NotchWidget.shown("music,meeting,nonsense,music") == [.music, .meeting]) // unknown and repeated names dropped
        #expect(NotchWidget.shown(NotchWidget.defaultRaw) == NotchWidget.allCases)
    }

    @Test func laysOutTheBentoGrid() {
        #expect(NotchWidget.rows([.meeting, .music, .reminder, .todo, .mac]) == [.wide(.meeting), .tall(.music, .reminder, .todo), .wide(.mac)])
        #expect(NotchWidget.rows([.music, .todo]) == [.pair(.music, .todo)])
        #expect(NotchWidget.rows([.todo, .mac, .reminder]) == [.wide(.todo), .wide(.mac), .wide(.reminder)]) // a lone small one takes the row
    }

    @Test func readsWhatAPlayerSays() {
        let music = NowPlaying.parse("Weightless\nMarconi Union\n116,5\n308\ntrue", player: "Music", bundleID: "com.apple.Music")
        #expect(music?.position == 116.5) // a German Mac's decimal comma
        #expect(music?.playing == true)
        let spotify = NowPlaying.parse("Song\nArtist\n10\n200000\nfalse", player: "Spotify", bundleID: "com.spotify.client")
        #expect(spotify?.duration == 200) // Spotify counts milliseconds
        #expect(NowPlaying.parse("", player: "Music", bundleID: "com.apple.Music") == nil) // stopped
    }

    @Test func showsTheFirstLetterOrThePickedEmoji() {
        #expect(HabitWeek.letter("  drink water") == "D")
        #expect(HabitWeek.letter("") == "•")
        let raw = HabitWeek.raw(["h1": "💧"])
        #expect(HabitWeek.icons(raw)["h1"] == "💧")
        #expect(HabitWeek.icons("not json").isEmpty)
    }

    @Test func aHabitKeepsItsColour() {
        #expect(HabitWeek.tint(for: "habit-a") == HabitWeek.tint(for: "habit-a")) // same id, same colour on every launch
    }
}
