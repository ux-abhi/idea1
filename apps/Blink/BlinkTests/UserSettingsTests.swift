// © Pexilim
@testable import Blink
import Testing

@Suite struct UserSettingsTests {
    @Test func groqKeyCheck() {
        #expect(GroqKey.isValid("gsk_" + String(repeating: "a", count: 40)))
        #expect(!GroqKey.isValid("sk-ant-" + String(repeating: "a", count: 40))) // another provider's key
        #expect(!GroqKey.isValid("gsk_abc def ghi jkl mno pqr")) // pasted with spaces
        #expect(!GroqKey.isValid("gsk_short"))
    }

    @Test func hiddenTabsRoundTrip() {
        let hidden: Set<NotchTab> = [.pocket, .habits]
        #expect(NotchTabsShown.hidden(NotchTabsShown.raw(hidden)) == hidden)
        #expect(NotchTabsShown.hidden("").isEmpty)
        #expect(NotchTabsShown.hidden("habits,nonsense") == [.habits]) // an old or unknown name is ignored
    }
}
