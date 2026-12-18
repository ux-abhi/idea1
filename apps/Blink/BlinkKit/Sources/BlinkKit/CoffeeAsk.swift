// © Pexilim
import Foundation

/// When the notch says "Enjoying Blink?" with a coffee link: after two weeks of use, then at most every two months,
/// three times in all, and never again once they've opened the coffee page. A thank-you, never a gate.
public enum CoffeeAsk {
    public static let daysBeforeAsking = 14
    public static let askAgainAfter: TimeInterval = 60 * 86_400
    public static let mostTimes = 3

    public static func isDue(daysUsed: Int, timesShown: Int, lastShown: Date?, gave: Bool, now: Date = .now) -> Bool {
        guard !gave, daysUsed >= daysBeforeAsking, timesShown < mostTimes else { return false }
        guard let lastShown else { return true }
        return now.timeIntervalSince(lastShown) >= askAgainAfter
    }
}
