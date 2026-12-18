// © Pexilim
import Foundation

/// The habit calendar (month and year views).
public enum HabitHistory {
    /// Days in `interval` (up to `today`) a habit was kept, out of the days it counts: its weekdays, from the day it was
    /// made. Skip and Not today leave a day out, and today counts only once it's ticked (no guilt, §36.2).
    public static func kept(_ habit: Habit, answers: [String: HabitAnswer], in interval: DateInterval, today: Date,
                            calendar: Calendar = .current) -> (kept: Int, counted: Int) {
        var day = calendar.startOfDay(for: interval.start), kept = 0, counted = 0
        let last = calendar.startOfDay(for: today)
        while day < interval.end, day <= last {
            let answer = answers[HabitDay.key(day, calendar: calendar)]
            let isToday = calendar.isDate(day, inSameDayAs: today)
            if habit.weekdays.contains(calendar.component(.weekday, from: day)), habit.canAnswer(day, fromWeekStart: true, calendar: calendar),
               answer != .skipped, answer != .notToday, answer == .done || !isToday {
                counted += 1
                if answer == .done { kept += 1 }
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return (kept, counted)
    }
}
