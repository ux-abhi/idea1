// © Pexilim
import BlinkKit
import Foundation
import Testing

struct HabitHistoryTests {
    let cal = Calendar(identifier: .gregorian)

    @Test func countsKeptDaysAndLeavesSkipsRestDaysAndTodayOut() throws {
        let mon = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 14))) // a Monday
        func day(_ n: Int) -> Date { cal.date(byAdding: .day, value: n, to: mon)! }
        let habit = Habit(id: "w", name: "Water", weekdays: [2, 3, 4, 5, 6], createdAt: mon) // weekdays only
        let answers: [String: HabitAnswer] = [HabitDay.key(day(0), calendar: cal): .done,
                                              HabitDay.key(day(1), calendar: cal): .skipped]
        let week = DateInterval(start: mon, end: day(7))
        // Mon done, Tue skipped (out), Wed + Thu missed, Fri = today unticked (out), Sat/Sun rest, Sat on = future.
        let r = HabitHistory.kept(habit, answers: answers, in: week, today: day(4), calendar: cal)
        #expect(r.kept == 1 && r.counted == 3)
        var ticked = answers; ticked[HabitDay.key(day(4), calendar: cal)] = .done
        let t = HabitHistory.kept(habit, answers: ticked, in: week, today: day(4), calendar: cal)
        #expect(t.kept == 2 && t.counted == 4) // a ticked today counts
    }
}
