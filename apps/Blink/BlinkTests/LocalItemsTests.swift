// © Pexilim
@testable import Blink
import BlinkKit
import Foundation
import Testing

@Suite struct LocalItemsTests {
    private let url = FileManager.default.temporaryDirectory.appending(path: "blink-tests-\(UUID().uuidString)/items.json")

    @Test func savesAndLoadsItems() throws {
        let note = BlinkItem(id: "n1", type: .note, title: "Groceries", body: "milk, eggs")
        try LocalItems.save([note], to: url)
        #expect(LocalItems.load(from: url) == [note])
    }

    @Test func keepsADamagedFileAside() throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: url)
        #expect(LocalItems.load(from: url).isEmpty)
        let kept = try FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path())
        #expect(kept.contains { $0.contains("damaged") }) // the user's notes aren't overwritten by the next save
    }
}

@Suite struct LocalHabitsTests {
    private let url = FileManager.default.temporaryDirectory.appending(path: "blink-tests-\(UUID().uuidString)/habits.json")

    @Test func savesAndLoadsHabitsWithAnswers() throws {
        let habit = Habit(id: "h1", name: "Drink water", createdAt: Date(timeIntervalSince1970: 1_800_000_000))
        let saved = LocalHabits(habits: [habit], answers: ["h1": ["2026-12-18": .done, "2026-12-17": .skipped]])
        try saved.save(to: url)
        #expect(LocalHabits.load(from: url) == saved)
    }

    @Test func startsEmptyWithoutAFile() {
        #expect(LocalHabits.load(from: url) == LocalHabits())
    }
}
