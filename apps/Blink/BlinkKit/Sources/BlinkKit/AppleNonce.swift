import CryptoKit
import Foundation

/// Sign in with Apple: Apple gets the SHA-256 of a one-time nonce, Blink Cloud gets the raw nonce and checks they match.
public enum AppleNonce {
    public static func make() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        precondition(SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess, "No secure random bytes")
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    /// Lowercase hex SHA-256, the form Apple and Supabase expect.
    public static func hashed(_ nonce: String) -> String {
        SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
