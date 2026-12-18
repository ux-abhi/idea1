// © Pexilim
import Testing
@testable import Blink

struct MacHealthTests {
    @Test func busyShareFromTicks() {
        // 30 user + 10 system + 60 idle ticks between samples: 40 % busy.
        #expect(MacHealth.busy(from: [100, 50, 1000, 0], to: [130, 60, 1060, 0]) == 0.4)
        #expect(MacHealth.busy(from: [1, 1, 1, 1], to: [1, 1, 1, 1]) == 0) // no time passed
        #expect(MacHealth.busy(from: [], to: [1, 2, 3, 4]) == 0) // a failed read
        #expect(MacHealth.busy(from: [UInt32.max - 9, 0, 0, 0], to: [10, 0, 20, 0]) == 0.5) // the counter wrapped
    }
}
