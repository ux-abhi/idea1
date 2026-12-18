// © Pexilim
#if os(macOS)
import BlinkKit
import Foundation

/// The notch edition's Google: signed in on this Mac (no server), its refresh token in the Keychain. Reads today's events
/// and books Google Meet calls straight with Google Calendar.
actor GoogleCalendar {
    struct Problem: Error { let message: String }

    private static let keychain = Keychain(service: Bundle.main.bundleIdentifier ?? "blink")
    private static let tokenAccount = "google.refreshToken"
    private static let emailKey = "google.email"
    private static let api = "https://www.googleapis.com/calendar/v3/calendars/primary/events"

    /// The signed-in Google address, or nil when Google isn't connected.
    nonisolated static var email: String? {
        (try? keychain.data(for: tokenAccount)) == nil ? nil : UserDefaults.standard.string(forKey: emailKey)
    }

    private let client: (id: String, secret: String)
    private var access: (token: String, until: Date)?

    /// Nil without Blink's Google client in the build (`GoogleSignIn.client`).
    init?(client: (id: String, secret: String)?) {
        guard let client else { return nil }
        self.client = client
    }

    /// Google's page in the browser, then the tokens traded here. Returns the Google address.
    func connect() async throws -> String {
        let answer = try await GoogleSignIn.authorize(clientID: client.id)
        let tokens = try await token(["code": answer.code, "code_verifier": answer.verifier,
                                      "grant_type": "authorization_code", "redirect_uri": answer.redirect])
        guard let refresh = tokens.refresh_token else { throw Problem(message: "Google didn't allow offline access. Try again.") }
        try Self.keychain.set(Data(refresh.utf8), for: Self.tokenAccount)
        let email = tokens.id_token.flatMap(Self.email(fromIDToken:)) ?? "Google"
        UserDefaults.standard.set(email, forKey: Self.emailKey)
        access = (tokens.access_token, .now.addingTimeInterval(Double(tokens.expires_in ?? 3600) - 60))
        return email
    }

    /// Forgets the sign-in here and revokes it at Google, so the access ends there too (the privacy policy promises it).
    func disconnect() {
        if let refresh = (try? Self.keychain.data(for: Self.tokenAccount)).flatMap({ String(data: $0, encoding: .utf8) }) {
            var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/revoke")!)
            request.httpMethod = "POST"
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            request.httpBody = Data("token=\(refresh.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")".utf8)
            Task { _ = try? await URLSession.shared.data(for: request) } // offline: the token is already gone from this Mac
        }
        try? Self.keychain.remove(Self.tokenAccount)
        UserDefaults.standard.removeObject(forKey: Self.emailKey)
        access = nil
    }

    /// Timed events on the primary calendar in `window`, as Blink's agenda events.
    func events(in window: DateInterval) async throws -> [AgendaEvent] {
        var url = URLComponents(string: Self.api)!
        let iso = ISO8601DateFormatter()
        url.queryItems = [.init(name: "timeMin", value: iso.string(from: window.start)), .init(name: "timeMax", value: iso.string(from: window.end)),
                          .init(name: "singleEvents", value: "true"), .init(name: "orderBy", value: "startTime"),
                          .init(name: "maxResults", value: "100")]
        let data = try await call(URLRequest(url: url.url!))
        return try Self.parseEvents(data)
    }

    /// Books the meeting with a Meet link and sends Google's invites. Returns the Meet link.
    func createMeet(title: String, start: Date, minutes: Int, guests: [String]) async throws -> URL? {
        var url = URLComponents(string: Self.api)!
        url.queryItems = [.init(name: "conferenceDataVersion", value: "1"), .init(name: "sendUpdates", value: "all")]
        var request = URLRequest(url: url.url!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let iso = ISO8601DateFormatter()
        let body: [String: Any] = [
            "summary": title,
            "start": ["dateTime": iso.string(from: start)],
            "end": ["dateTime": iso.string(from: start.addingTimeInterval(Double(minutes) * 60))],
            "attendees": guests.map { ["email": $0] },
            "conferenceData": ["createRequest": ["requestId": UUID().uuidString, "conferenceSolutionKey": ["type": "hangoutsMeet"]]],
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let data = try await call(request)
        struct Created: Decodable { let hangoutLink: String? }
        return (try? JSONDecoder().decode(Created.self, from: data))?.hangoutLink.flatMap(URL.init(string:))
    }

    // MARK: - Google's answers

    /// This Mac's events plus Google's; a Google calendar also added to macOS Calendar shows once.
    nonisolated static func merge(_ mac: [AgendaEvent], _ google: [AgendaEvent]) -> [AgendaEvent] {
        let seen = Set(mac.map { "\($0.title)|\($0.start.timeIntervalSince1970)" })
        return mac + google.filter { !seen.contains("\($0.title)|\($0.start.timeIntervalSince1970)") }
    }

    /// Timed events only (all-day ones have `date`, not `dateTime`); cancelled ones are left out.
    nonisolated static func parseEvents(_ data: Data) throws -> [AgendaEvent] {
        struct Time: Decodable { let dateTime: String? }
        struct Person: Decodable { let email: String?; let displayName: String?; let `self`: Bool?; let responseStatus: String? }
        struct Item: Decodable {
            let id: String; let status: String?; let summary: String?; let location: String?
            let hangoutLink: String?; let htmlLink: String?; let start: Time; let end: Time; let attendees: [Person]?
        }
        struct List: Decodable { let items: [Item]? }
        let iso = ISO8601DateFormatter()
        let isoFraction = ISO8601DateFormatter()
        isoFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let date = { (text: String?) in text.flatMap { iso.date(from: $0) ?? isoFraction.date(from: $0) } }
        return try JSONDecoder().decode(List.self, from: data).items?.compactMap { item in
            guard item.status != "cancelled", let start = date(item.start.dateTime), let end = date(item.end.dateTime) else { return nil }
            return AgendaEvent(extID: item.id, source: "google", title: item.summary ?? "Busy", start: start, end: end,
                               location: item.location, url: (item.hangoutLink ?? item.htmlLink).flatMap(URL.init(string:)),
                               attendees: (item.attendees ?? []).filter { $0.`self` != true }.compactMap { $0.displayName ?? $0.email },
                               accepted: item.attendees.map { $0.filter { $0.`self` != true && $0.responseStatus == "accepted" }.count })
        } ?? []
    }

    /// The address inside Google's ID token (a JWT: its middle part is base64url JSON). It came straight from Google over
    /// TLS, so it is only read for display, never trusted for anything else.
    nonisolated static func email(fromIDToken token: String) -> String? {
        let parts = token.split(separator: ".")
        guard parts.count == 3 else { return nil }
        var base64 = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        guard let data = Data(base64Encoded: base64),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return json["email"] as? String
    }

    // MARK: - Tokens

    private struct Tokens: Decodable { let access_token: String; let refresh_token: String?; let id_token: String?; let expires_in: Int? }

    private func call(_ request: URLRequest) async throws -> Data {
        var request = request
        request.setValue("Bearer \(try await accessToken())", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200...299: return data
        case 401, 403: access = nil; throw Problem(message: "Google needs you to connect again in Settings › Calendar.")
        default: throw Problem(message: "Google Calendar didn't answer. Try again in a moment.")
        }
    }

    private func accessToken() async throws -> String {
        if let access, access.until > .now { return access.token }
        guard let data = try? Self.keychain.data(for: Self.tokenAccount), let refresh = String(data: data, encoding: .utf8) else {
            throw Problem(message: "Connect Google in Settings › Calendar first.")
        }
        let tokens = try await token(["refresh_token": refresh, "grant_type": "refresh_token"])
        access = (tokens.access_token, .now.addingTimeInterval(Double(tokens.expires_in ?? 3600) - 60))
        return tokens.access_token
    }

    /// Google's token endpoint; the Desktop client's secret is public by Google's rules for installed apps.
    private func token(_ fields: [String: String]) async throws -> Tokens {
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var form = URLComponents()
        form.queryItems = (fields.merging(["client_id": client.id, "client_secret": client.secret]) { $1 }).map { .init(name: $0.key, value: $0.value) }
        request.httpBody = Data((form.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B").utf8)
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 400 || status == 401 {
            // invalid_grant: the user removed Blink's access in their Google account.
            if fields["grant_type"] == "refresh_token" { disconnect() }
            throw Problem(message: "Google needs you to connect again in Settings › Calendar.")
        }
        guard status == 200, let tokens = try? JSONDecoder().decode(Tokens.self, from: data) else {
            throw Problem(message: "Couldn't reach Google. Check your connection.")
        }
        return tokens
    }
}
#endif
