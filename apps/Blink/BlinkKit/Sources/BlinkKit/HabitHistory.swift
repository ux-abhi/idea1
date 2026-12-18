// © Pexilim
import Foundation

/// The habit calendar (month and year views): how much of a day's habits were kept.
public enum HabitHistory {
    /// The share of the habits due on `day` that were done, or nil when none was due. A habit counts from the day it was
    /// made, on its weekdays; Skip and Not today take it out of the day instead of counting against it (no guilt, §36.2).
    public static func kept(_ habits: [Habit], answers: [String: [String: HabitAnswer]], on day: Date,
                            calendar: Calendar = .current) -> Double? {
        let key = HabitDay.key(day, calendar: calendar)
        let weekday = calendar.component(.weekday, from: day)
        let due = habits.filter { habit in
            let answer = answers[habit.id]?[key]
            return habit.weekdays.contains(weekday)
                && calendar.startOfDay(for: habit.createdAt) <= calendar.startOfDay(for: day)
                && answer != .skipped && answer != .notToday
        }
        guard !due.isEmpty else { return nil }
        return Double(due.filter { answers[$0.id]?[key] == .done }.count) / Double(due.count)
    }
}
