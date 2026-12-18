// © Pexilim
@testable import Blink
import Testing

struct GroqChatTests {
    @Test func readsStreamedWords() {
        #expect(GroqChat.delta(#"data: {"choices":[{"delta":{"content":"Hi"}}]}"#) == "Hi")
        #expect(GroqChat.delta(#"data: {"choices":[{"delta":{"role":"assistant"}}]}"#) == nil) // the first chunk has no words
        #expect(GroqChat.delta("data: [DONE]") == nil)
        #expect(GroqChat.delta(": keep-alive") == nil)
    }
}
