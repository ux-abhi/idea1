// © Pexilim
@testable import Blink
import Foundation
import Testing

@MainActor @Suite struct OnboardingAccountTests {
    @Test func anotherAccountSeesOnboardingAgain() throws {
        let name = "blink.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(true, forKey: "onboarding.done")

        AppModel.noteSignedIn("a@example.com", defaults: defaults) // first time noted: keeps the finished onboarding
        #expect(defaults.bool(forKey: "onboarding.done"))
        AppModel.noteSignedIn("a@example.com", defaults: defaults) // same account back
        #expect(defaults.bool(forKey: "onboarding.done"))
        AppModel.noteSignedIn("b@example.com", defaults: defaults) // someone else
        #expect(!defaults.bool(forKey: "onboarding.done"))
    }
}
