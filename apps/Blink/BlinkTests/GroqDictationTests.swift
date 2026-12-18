// © Pexilim
@testable import Blink
import Testing

struct GroqDictationTests {
    @Test func keepsTheTidyUpUnlessItAddsWords() {
        #expect(GroqDictation.keep(raw: "um so send the deck", cleaned: "So send the deck.", words: []) == "So send the deck.")
        let raw = "send it"
        #expect(GroqDictation.keep(raw: raw, cleaned: "Please send it to the whole team right now.", words: []) == raw) // made up words
    }

    @Test func dropsANameTackedOnTheEnd() {
        #expect(GroqDictation.keep(raw: "send the deck", cleaned: "Send the deck. Blink", words: ["Blink"]) == "Send the deck.")
        // A real fix of a misheard name stays.
        #expect(GroqDictation.keep(raw: "talk to pixel him", cleaned: "Talk to Pexilim.", words: ["Pexilim"]) == "Talk to Pexilim.")
    }

    @Test func hintsByLanguage() {
        #expect(GroqDictation.hints("hi-IN").prompt != nil) // Hinglish example, no pinned language
        #expect(GroqDictation.hints("de-DE").language == "de")
    }
}
