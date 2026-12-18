// © Pexilim
@testable import Blink
import BlinkKit
import Foundation
import Testing

struct GoogleCalendarTests {
    @Test func readsTimedEventsAndSkipsTheRest() throws {
        let json = #"""
        {"items":[
          {"id":"a","summary":"Standup","start":{"dateTime":"2026-12-18T09:00:00+01:00"},"end":{"dateTime":"2026-12-18T09:15:00+01:00"},
           "hangoutLink":"https://meet.google.com/abc-defg-hij","attendees":[{"email":"me@x.com","self":true,"responseStatus":"accepted"},{"email":"sam@x.com","displayName":"Sam","responseStatus":"accepted"}]},
          {"id":"b","summary":"Holiday","start":{"date":"2026-12-18"},"end":{"date":"2026-12-19"}},
          {"id":"c","status":"cancelled","summary":"Gone","start":{"dateTime":"2026-12-18T10:00:00Z"},"end":{"dateTime":"2026-12-18T11:00:00Z"}}
        ]}
        """#
        let events = try GoogleCalendar.parseEvents(Data(json.utf8))
        #expect(events.map(\.title) == ["Standup"]) // all-day and cancelled ones are left out
        #expect(events.first?.url?.host() == "meet.google.com")
        #expect(events.first?.attendees == ["Sam"]) // not you
        #expect(events.first?.accepted == 1) // Sam said yes; your own yes isn't counted
    }

    @Test func showsAnEventInBothCalendarsOnce() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let mac = AgendaEvent(extID: "1", title: "Standup", start: start, end: start + 900)
        let google = [AgendaEvent(extID: "g1", source: "google", title: "Standup", start: start, end: start + 900),
                      AgendaEvent(extID: "g2", source: "google", title: "Review", start: start + 3600, end: start + 5400)]
        #expect(GoogleCalendar.merge([mac], google).map(\.title) == ["Standup", "Review"])
    }

    @Test func readsTheAddressInGooglesIDToken() {
        let payload = Data(#"{"email":"sam@example.com"}"#.utf8).base64EncodedString()
            .replacingOccurrences(of: "=", with: "").replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
        #expect(GoogleCalendar.email(fromIDToken: "x.\(payload).y") == "sam@example.com")
        #expect(GoogleCalendar.email(fromIDToken: "nonsense") == nil)
    }
}
