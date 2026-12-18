// © Pexilim
import BlinkKit
import Foundation
import Testing

struct CoffeeAskTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func waitsTwoWeeksThenAsksRarelyAndStops() {
        #expect(!CoffeeAsk.isDue(daysUsed: 13, timesShown: 0, lastShown: nil, gave: false, now: now))
        #expect(CoffeeAsk.isDue(daysUsed: 14, timesShown: 0, lastShown: nil, gave: false, now: now))
        #expect(!CoffeeAsk.isDue(daysUsed: 40, timesShown: 1, lastShown: now - 59 * 86_400, gave: false, now: now))
        #expect(CoffeeAsk.isDue(daysUsed: 80, timesShown: 1, lastShown: now - 60 * 86_400, gave: false, now: now))
        #expect(!CoffeeAsk.isDue(daysUsed: 300, timesShown: 3, lastShown: now - 400 * 86_400, gave: false, now: now)) // three times at most
        #expect(!CoffeeAsk.isDue(daysUsed: 300, timesShown: 1, lastShown: now - 400 * 86_400, gave: true, now: now)) // never after they gave
    }
}
