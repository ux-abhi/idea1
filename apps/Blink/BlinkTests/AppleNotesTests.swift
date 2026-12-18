// © Pexilim
@testable import Blink
import BlinkKit
import Foundation
import Testing

struct AppleNotesTests {
    private let then = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func readsWhatNotesSends() {
        let notes = AppleNotes.parse("x-1\u{1F}2026-12-18T17:00:00\u{1F}Groceries\nmilk\u{1E}x-2\u{1F}bad\u{1F}Empty date\u{1E}")
        #expect(notes.map(\.id) == ["x-1", "x-2"])
        #expect(notes[0].text == "Groceries\nmilk")
    }

    @Test func writesSafeHTMLAndScript() {
        #expect(AppleNotes.html(title: "A <b>", body: "x & y") == "<div>A &lt;b&gt;</div><div>x &amp; y</div>")
        #expect(AppleNotes.literal(#"say "hi" \ bye"#) == #"say \"hi\" \\ bye"#) // can't break out of the script string
    }

    @Test func changedLastWinsAndDeletesFollow() {
        let local = [BlinkItem(id: "a", type: .note, title: "Old", updatedAt: then),
                     BlinkItem(id: "b", type: .note, title: "Gone in Notes", updatedAt: then),
                     BlinkItem(id: "c", type: .note, title: "Never pushed", updatedAt: then)]
        let apple = [AppleNotes.Note(id: "x-a", modified: then + 60, text: "New\nbody"),
                     AppleNotes.Note(id: "x-new", modified: then, text: "Made in Notes")]
        let merged = NotesMerge.merge(local: local, links: ["a": "x-a", "b": "x-b"], apple: apple, makeID: { "n" })
        #expect(merged.notes.map(\.title) == ["New", "Never pushed", "Made in Notes"])
        #expect(merged.notes.first?.body == "body")
        #expect(merged.toPush == ["c"])
        #expect(merged.links == ["a": "x-a", "n": "x-new"])
    }
}
