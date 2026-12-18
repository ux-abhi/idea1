// © Pexilim
import BlinkKit
import Foundation
import Testing

struct HabitHistoryTests {
    let cal = Calendar(identifier: .gregorian)

    @Test func countsDoneOutOfDueAndLeavesSkipsOut() throws {
        let day = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 16))) // a Wednesday
        let made = day.addingTimeInterval(-30 * 86_400)
        let water = Habit(id: "w", name: "Water", createdAt: made)
        let read = Habit(id: "r", name: "Read", createdAt: made)
        let walk = Habit(id: "k", name: "Walk", createdAt: made)
        let weekend = Habit(id: "e", name: "Long run", weekdays: [1, 7], createdAt: made) // not due on a Wednesday
        let later = Habit(id: "l", name: "New", createdAt: day.addingTimeInterval(86_400)) // made the day after
        let key = HabitDay.key(day, calendar: cal)
        let answers: [String: [String: HabitAnswer]] = ["w": [key: .done], "r": [key: .skipped]]
        #expect(HabitHistory.kept([water, read, walk, weekend, later], answers: answers, on: day, calendar: cal) == 0.5) // 1 of water+walk
        #expect(HabitHistory.kept([read], answers: answers, on: day, calendar: cal) == nil) // skipped: not counted against
        #expect(HabitHistory.kept([weekend], answers: answers, on: day, calendar: cal) == nil)
    }
}
