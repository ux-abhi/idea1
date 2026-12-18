// © Pexilim
import Foundation

/// Blink Pro is free for the first 7 days of a Blink Cloud account, no card needed.
public enum ProTrial {
    public static let length: TimeInterval = 7 * 86_400

    /// Whole days left, counting today's part as a day: 7 right after sign-up, 1 on the last day, 0 once it's over.
    public static func daysLeft(accountCreated: Date, now: Date = .now) -> Int {
        let left = accountCreated.addingTimeInterval(length).timeIntervalSince(now)
        return left > 0 ? Int((left / 86_400).rounded(.up)) : 0
    }
}
