// © Pexilim
import Foundation

/// When Blink asks "How's Blink so far?": after three days of use, once more two weeks after the first ask, then never.
public enum FeedbackAsk {
    public static let daysBeforeAsking = 3
    public static let askAgainAfter: TimeInterval = 14 * 86_400

    public static func isDue(daysUsed: Int, timesShown: Int, lastShown: Date?, now: Date = .now) -> Bool {
        guard daysUsed >= daysBeforeAsking else { return false }
        switch timesShown {
        case 0: return true
        case 1: return lastShown.map { now.timeIntervalSince($0) >= askAgainAfter } ?? true
        default: return false
        }
    }
}
