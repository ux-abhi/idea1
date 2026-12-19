// © Pexilim
import Foundation
import ImageIO
import LocalAuthentication
import Supabase
import CoreMedia
import Testing
@testable import BlinkKit

@Suite struct ServerConfigTests {
    @Test func keepsOnlySchemeAndHost() throws {
        let config = try ServerConfig.validate(url: "  https://Example.supabase.co/rest/v1?x=1 ", key: " sb_publishable_abc ")
        #expect(config.url.absoluteString == "https://example.supabase.co")
        #expect(config.publishableKey == "sb_publishable_abc")
        #expect(config.host == "example.supabase.co")
    }

    @Test(arguments: [
        ("http://example.supabase.co", ServerConfig.Problem.notHTTPS),
        ("example.supabase.co", .invalidURL),
        ("", .invalidURL),
        ("https://user:pw@example.supabase.co", .invalidURL),
    ])
    func rejectsBadURLs(url: String, problem: ServerConfig.Problem) {
        #expect(throws: problem) { try ServerConfig.validate(url: url, key: "sb_publishable_abc") }
    }

    @Test func rejectsEmptyAndSecretKeys() {
        let url = "https://example.supabase.co"
        #expect(throws: ServerConfig.Problem.emptyKey) { try ServerConfig.validate(url: url, key: "  ") }
        #expect(throws: ServerConfig.Problem.secretKey) { try ServerConfig.validate(url: url, key: "sb_secret_abc") }
        #expect(throws: ServerConfig.Problem.secretKey) { try ServerConfig.validate(url: url, key: jwt(role: "service_role")) }
        #expect(throws: Never.self) { try ServerConfig.validate(url: url, key: jwt(role: "anon")) }
    }

    private func jwt(role: String) -> String {
        let payload = Data(#"{"iss":"supabase","role":"\#(role)"}"#.utf8).base64EncodedString()
            .replacingOccurrences(of: "=", with: "")
        return "eyJhbGciOiJIUzI1NiJ9.\(payload).sig"
    }
}

@Suite struct MoodTests {
    private let tokens = Tokens.json

    @Test func everyTintMatchesItsToken() throws {
        let blink = try #require(tokens["blink"] as? [String: Any])
        for tint in MoodTint.allCases {
            guard let token = tint.token else { continue }
            let entry = try #require(blink[token] as? [String: Any], "missing \(token)")
            let expected = entry["maps"] as? String ?? (entry["value"] as? String == "#FFFFFF" ? "white" : nil)
            #expect(tint.appleName == expected, "\(token)")
        }
    }

    @Test func moodsMapToTheArchitectureTable() {
        #expect(Mood.headsUp.tint == .headsUp)
        #expect(Mood.important.tint == .important)
        #expect(Mood.thinking.tint == .thinking)
        #expect(Mood.done.tint == .done)
        #expect(Mood.concerned.tint == .attention)
        #expect(Mood.celebrate.tint == .celebrate)
        #expect(Mood.focus.tint == .dimmed && Mood.focus.pose == .closed)
        #expect(Mood.done.pose.bite == 1 && Mood.celebrate.pose.bite == 1)
        #expect(Mood.headsUp.pose == .wide && Mood.idle.pose == .pill)
    }

    /// Never colour alone: moods sharing a colour differ in shape, and every mood has its own word.
    @Test func noMoodReliesOnColourAlone() {
        #expect(Set(Mood.allCases.map(\.word)).count == Mood.allCases.count)
        for a in Mood.allCases {
            for b in Mood.allCases where a != b && a.tint == b.tint && a.pose == b.pose {
                // Morning is Idle reached by an opening animation; that pair is allowed by §7.
                #expect(Set([a, b]) == [.idle, .morning], "\(a) and \(b) look the same")
            }
        }
    }
}

@Suite struct TokensTests {
    @Test func motionMatchesTokensJSON() throws {
        let motion = try #require(Tokens.json["motion"] as? [String: Any])
        let springs = try #require(motion["spring"] as? [String: [String: Any]])
        let timing = try #require(motion["timing"] as? [String: [String: Any]])
        func spring(_ name: String) -> Tokens.Spring? {
            guard let s = springs[name], let r = s["response"] as? Double, let d = s["damping"] as? Double else { return nil }
            return .init(response: r, damping: d)
        }
        func dur(_ name: String) -> Double? { timing[name]?["dur"] as? Double }
        let m = Tokens.Motion.self

        #expect(spring("eyeShape") == m.eyeShape)
        #expect(spring("success") == m.success)
        #expect(spring("focus") == m.focus)
        #expect(spring("peek") == m.peek)
        #expect(spring("open") == m.open)
        #expect(spring("close") == m.close)
        #expect(spring("content") == m.content)
        #expect((motion["hover"] as? [String: Any])?["intentIn"] as? Double == m.hoverIntentIn)
        #expect((motion["hover"] as? [String: Any])?["graceOut"] as? Double == m.hoverGraceOut)
        #expect((motion["choreography"] as? [String: Any])?["contentDelay"] as? Double == m.contentDelay)
        #expect(dur("blinkClose") == m.blinkClose.dur)
        #expect(dur("blinkOpen") == m.blinkOpen.dur)
        #expect(dur("moodTint") == m.moodTint.dur)
        #expect(dur("contentOut") == m.contentOut.dur)
        #expect(dur("importantPulse") == m.importantPulse.dur)
        #expect(dur("morningOpen") == m.morningOpen.dur)
        #expect(dur("sleepyClose") == m.sleepyClose.dur)
        #expect(dur("celebrateBurst") == m.celebrateBurst.dur)
        #expect(dur("thinkingCycle") == m.thinkingCycle.dur)
        #expect(timing["thinkingCycle"]?["slowDur"] as? Double == m.thinkingSlowDur)
        #expect(timing["thinkingCycle"]?["slowAfter"] as? Double == m.thinkingSlowAfter)
        #expect(timing["thinkingCycle"]?["freezeAfter"] as? Double == m.thinkingFreezeAfter)
        #expect(timing["celebrateBurst"]?["maxParticles"] as? Int == m.celebrateMaxParticles)
        #expect(timing["blinkInterval"]?["min"] as? Double == m.blinkIntervalMin)
        #expect(timing["blinkInterval"]?["max"] as? Double == m.blinkIntervalMax)
        #expect(timing["blinkInterval"]?["doubleBlinkChance"] as? Double == m.doubleBlinkChance)
        #expect(springs["eyeShape"]?["rm"] as? String == "crossfade \(m.eyeShapeReduceMotion.dur)")

        let fps = try #require(motion["fps"] as? [String: Any])
        #expect((fps["ambient"] as? [String: Any])?["preferred"] as? Double == m.ambientFPS)
        let hold = try #require(motion["hold"] as? [String: Any])
        #expect(hold["done"] as? Double == Tokens.Hold.done)
        #expect(hold["celebrate"] as? Double == Tokens.Hold.celebrate)
        let radius = try #require((Tokens.json["shape"] as? [String: Any])?["radius"] as? [String: Any])
        #expect(radius["notchRest"] as? Double == Tokens.Radius.notchRest)
        #expect(radius["notchOpen"] as? Double == Tokens.Radius.notchOpen)
        let glow = try #require(Tokens.json["glow"] as? [String: Any])
        #expect(glow["alpha"] as? Double == Tokens.Glow.alpha)
        #expect(glow["blurPt"] as? Double == Tokens.Glow.blur)
    }
}

@Suite struct AppLockTests {
    @Test func relocksAfterFiveMinutesAway() {
        let now = Date.now
        #expect(!AppLock.shouldRelock(awaySince: nil, now: now))
        #expect(!AppLock.shouldRelock(awaySince: now.addingTimeInterval(-299), now: now))
        #expect(AppLock.shouldRelock(awaySince: now.addingTimeInterval(-300), now: now))
        #expect(!AppLock.shouldRelock(awaySince: now.addingTimeInterval(-300), now: now, after: 900))
        #expect(AppLock.shouldRelock(awaySince: now.addingTimeInterval(-60), now: now, after: 60))
    }
}

@Suite struct ServerProblemTests {
    @Test func putsErrorsIntoWords() {
        #expect(ServerProblem(URLError(.notConnectedToInternet)) == .unreachable)
        #expect(ServerProblem(AuthError.sessionMissing) == .signedOut)
        let wrong = AuthError.api(message: "Invalid login credentials", errorCode: .invalidCredentials,
                                  underlyingData: Data(), underlyingResponse: HTTPURLResponse())
        #expect(ServerProblem(wrong) == .wrongLogin)
    }
}

@Suite struct ServerUpdateTests {
    private func m(_ file: String) -> ServerSetup.Migration { ServerSetup.Migration(fileName: file)! }

    @Test func onlyMissingChangesRunAndRepeatedNamesAreCounted() {
        let bundled = [m("20260001_core.sql"), m("20260002_audit_fixes.sql"), m("20260003_money.sql"), m("20260004_audit_fixes.sql"), m("20260005_canvas.sql")]
        // Blink's installer: the same versions on record.
        let installed: [ServerSetup.Migration.Applied] = [.init(version: "20260001", name: "core"), .init(version: "20260002", name: "audit_fixes")]
        #expect(ServerSetup.Migration.pending(bundled, record: installed).map(\.name) == ["money", "audit_fixes", "canvas"])
        // Set up with other tools: other versions, same names; both audit_fixes are there, canvas isn't.
        let other: [ServerSetup.Migration.Applied] = [.init(version: "90000001", name: "core"), .init(version: "90000002", name: "audit_fixes"),
                                                      .init(version: "90000003", name: "money"), .init(version: "90000004", name: "audit_fixes")]
        #expect(ServerSetup.Migration.pending(bundled, record: other).map(\.name) == ["canvas"])
        // Only one audit_fixes on record: the second one still runs.
        #expect(ServerSetup.Migration.pending(bundled, record: Array(other.prefix(3))).map(\.version) == ["20260004", "20260005"])
    }

    @Test func onlySupabaseHostsCanBeUpdated() {
        #expect(BlinkServer.projectRef(URL(string: "https://eatcilcjooatetndcsxo.supabase.co")!) == "eatcilcjooatetndcsxo")
        #expect(BlinkServer.projectRef(URL(string: "https://evil.supabase.co.example.com")!) == nil)
        #expect(BlinkServer.projectRef(URL(string: "https://a.b.supabase.co")!) == nil)
    }

    @Test func packageFingerprintFollowsContentNotOrder() {
        let a = (path: "functions/chat/index.ts", data: Data("one".utf8)), b = (path: "migrations/1_core.sql", data: Data("two".utf8))
        #expect(ServerSetup.packageID([a, b]) == ServerSetup.packageID([b, a]))
        #expect(ServerSetup.packageID([a, b]) != ServerSetup.packageID([a, (path: b.path, data: Data("changed".utf8))]))
        #expect(ServerSetup.packageID([a]).count == 32)
    }
}

@Suite struct WeekReviewTests {
    @Test func showsSundayAndMondayUntilClosed() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
        cal.firstWeekday = 2 // weeks start on Monday, as in most of Europe
        let day = { (d: Int) in cal.date(from: DateComponents(year: 2026, month: 10, day: d, hour: 10))! }
        let sunday = day(25), monday = day(26), tuesday = day(27)
        #expect(WeekReview.isShowing(now: sunday, closedWeek: nil, calendar: cal))
        #expect(WeekReview.isShowing(now: monday, closedWeek: nil, calendar: cal))
        #expect(!WeekReview.isShowing(now: tuesday, closedWeek: nil, calendar: cal))
        // Closed on Sunday: gone on Monday too, though Monday starts a new week here.
        let closed = WeekReview.reviewedWeek(now: sunday, calendar: cal)
        #expect(!WeekReview.isShowing(now: monday, closedWeek: closed, calendar: cal))
        #expect(WeekReview.reviewedWeek(now: monday, calendar: cal) == closed)
    }
}

@Suite struct ShortcutTests {
    /// The app's list and design/shortcuts.json (which the website reads) must match exactly.
    @Test func appListMatchesTheSharedFile() throws {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../../../../../design/shortcuts.json").standardized
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        let groups = try #require(json?["groups"] as? [[String: Any]])
        let fromFile = groups.map { group in
            Shortcuts.Group(name: group["name"] as? String ?? "",
                            items: (group["items"] as? [[String: String]] ?? []).map { Shortcuts.Item(keys: $0["keys"] ?? "", what: $0["what"] ?? "") })
        }
        #expect(fromFile == Shortcuts.all)
    }
}

extension Tokens {
    /// design/tokens.json, read from the repo.
    nonisolated(unsafe) static let json: [String: Any] = {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../../../../../design/tokens.json").standardized
        let data = (try? Data(contentsOf: url)) ?? Data("{}".utf8)
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }()
}

@Suite struct AgendaTests {
    private let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        return c
    }()
    private func at(_ h: Int, _ m: Int, day: Int = 11) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 10, day: day, hour: h, minute: m))!
    }
    private func event(_ title: String, _ start: Date, minutes: Double = 30) -> AgendaEvent {
        AgendaEvent(extID: title, title: title, start: start, end: start.addingTimeInterval(minutes * 60))
    }

    @Test func statusLineCountsDownThenCountsUp() {
        let agenda = Agenda(events: [event("Review", at(15, 0))], reminders: [])
        #expect(agenda.statusLine(now: at(14, 48), calendar: cal) == "Review in 12 min")
        #expect(agenda.statusLine(now: at(14, 59, ).addingTimeInterval(30), calendar: cal) == "Review in 1 min")
        #expect(agenda.statusLine(now: at(15, 0), calendar: cal) == "Review now")
        #expect(agenda.statusLine(now: at(15, 3), calendar: cal) == "Review · started 3 min ago")
        #expect(agenda.statusLine(now: at(15, 30), calendar: cal) == "All clear") // ended
    }

    @Test func farEventsShowTheTimeAndTomorrowIsNotToday() {
        let agenda = Agenda(events: [event("Lunch", at(13, 0)), event("Tomorrow", at(9, 0, day: 12))], reminders: [])
        #expect(agenda.statusLine(now: at(9, 0), calendar: cal).hasPrefix("Next: Lunch at "))
        #expect(agenda.today(now: at(14, 0), calendar: cal).isEmpty)
        #expect(agenda.next(after: at(14, 0))?.title == "Tomorrow")
    }

    @Test func remindersShowWhenNoEventsAreLeft() {
        let one = Agenda(events: [], reminders: [AgendaReminder(id: "1", title: "Pay rent", due: nil)])
        #expect(one.statusLine(now: at(9, 0), calendar: cal) == "All clear") // undated: not due today
        #expect(Agenda.empty.statusLine(now: at(9, 0), calendar: cal) == "All clear")
    }

    @Test func meetingCuesFollowTheClock() {
        let review = event("Review", at(15, 0))
        let agenda = Agenda(events: [review], reminders: [])
        #expect(agenda.cue(now: at(14, 49)) == nil)
        #expect(agenda.cue(now: at(14, 50)) == .headsUp(review))
        #expect(agenda.cue(now: at(14, 56)) == .headsUp(review))
        #expect(agenda.cue(now: at(14, 57)) == .imminent(review)) // T−3 is P0
        #expect(agenda.cue(now: at(15, 4)) == .imminent(review))
        #expect(agenda.cue(now: at(15, 5)) == nil)
        #expect(agenda.nextCueChange(after: at(14, 0)) == at(14, 50))
        #expect(agenda.nextCueChange(after: at(14, 50)) == at(14, 57))
        #expect(agenda.nextCueChange(after: at(15, 5)) == nil)
    }

    @Test func aLongMeetingDoesNotHideTheNextOne() {
        let long = event("Workshop", at(13, 0), minutes: 180)
        let next = event("Call", at(14, 0))
        #expect(Agenda(events: [long, next], reminders: []).cue(now: at(13, 55)) == .headsUp(next))
    }

    @Test func briefLineAndJoinLinks() {
        let agenda = Agenda(events: [event("A", at(10, 0)), event("B", at(16, 0)), event("C", at(9, 0, day: 12))],
                            reminders: [AgendaReminder(id: "1", title: "x", due: nil), AgendaReminder(id: "2", title: "y", due: nil)])
        #expect(agenda.briefLine(now: at(7, 0), calendar: cal).hasPrefix("2 meetings · first at "))
        #expect(agenda.briefLine(now: at(7, 0), calendar: cal).hasSuffix(" · 2 reminders"))
        #expect(Agenda.empty.briefLine(now: at(7, 0), calendar: cal) == "No meetings today")
        #expect(Agenda.empty.briefLine(now: at(7, 0), tasksDue: 2, calendar: cal) == "No meetings today · 2 tasks due")
        // Move to tomorrow: same time tomorrow when timed, 9:00 tomorrow otherwise.
        let moved = EveningCheck.movedToTomorrow(at(15, 30), timed: true, now: at(20, 0), calendar: cal)
        #expect(cal.dateComponents([.day, .hour, .minute], from: moved) == cal.dateComponents([.day, .hour, .minute], from: at(15, 30).addingTimeInterval(86_400)))
        let dayOnly = EveningCheck.movedToTomorrow(at(0, 0), timed: false, now: at(20, 0), calendar: cal)
        #expect(cal.component(.hour, from: dayOnly) == 9 && cal.isDate(dayOnly, inSameDayAs: at(12, 0).addingTimeInterval(86_400)))
        let zoom = AgendaEvent(extID: "z", title: "Z", start: at(9, 0), end: at(10, 0), location: " https://zoom.us/j/1 ")
        #expect(zoom.joinURL?.host() == "zoom.us")
        #expect(AgendaEvent(extID: "r", title: "R", start: at(9, 0), end: at(10, 0), location: "Room 4").joinURL == nil)
        #expect(AgendaEvent(extID: "p", title: "P", start: at(9, 0), end: at(10, 0), location: "https://acme-careers.example/login").joinURL == nil)
        #expect(AgendaEvent(extID: "u", title: "U", start: at(9, 0), end: at(10, 0), url: URL(string: "https://evil.example/j")).joinURL == nil)
    }

    @Test func canvasPlacesNewNodesWithoutStacking() {
        let project = SpaceNode(spaceID: "s", kind: .project, x: 0, y: 0)
        var taken = [project]
        for _ in 0..<10 {
            let spot = CanvasLayout.freeSpot(around: (0, 0), taken: taken)
            #expect(!taken.contains { abs($0.x - spot.x) < 230 && abs($0.y - spot.y) < 150 })
            taken.append(SpaceNode(spaceID: "s", kind: .task, ref: UUID().uuidString, x: spot.x, y: spot.y))
        }
        #expect(project.contains(x: 100, y: 30) && !project.contains(x: 200, y: 0))
    }

    @Test func overlappingMeetingsShareTheColumn() {
        let t0 = Date(timeIntervalSince1970: 0)
        let at = { (m: Double, len: Double, id: String) in AgendaEvent(extID: id, title: id, start: t0.addingTimeInterval(m * 60), end: t0.addingTimeInterval((m + len) * 60)) }
        let lanes = EventLane.layout([at(0, 60, "a"), at(30, 60, "b"), at(60, 30, "c"), at(120, 30, "d")])
        let byID = Dictionary(uniqueKeysWithValues: lanes.map { ($0.event.extID, $0) })
        #expect(byID["a"]?.lane == 0 && byID["b"]?.lane == 1 && byID["c"]?.lane == 0) // c starts when a ends
        #expect(byID["a"]?.of == 2 && byID["c"]?.of == 2)
        #expect(byID["d"]?.lane == 0 && byID["d"]?.of == 1) // on its own later
    }

    @Test func blankNotesAreOnlyWhitespace() {
        #expect(BlinkItem(id: "1", type: .note, title: " ", body: "\n\t").isBlank)
        #expect(!BlinkItem(id: "2", type: .note, title: "", body: "x").isBlank)
        #expect(!BlinkItem(id: "3", type: .note, title: "Plan", body: "").isBlank)
    }

    @Test func canvasSpotsStayOnTheSheet() {
        #expect(CanvasLayout.onSheet((4130, 1300)) == (3860, 1300))
        #expect(CanvasLayout.onSheet((-50, -50)) == (140, 90))
        #expect(CanvasLayout.onSheet((2000, 1300)) == (2000, 1300))
    }

    @Test func aSectionCarriesWhatSitsInsideIt() {
        let section = SpaceNode(spaceID: "s", kind: .section, x: 500, y: 500, w: 400, h: 300)
        let inside = SpaceNode(spaceID: "s", kind: .task, ref: "a", x: 600, y: 550)
        let outside = SpaceNode(spaceID: "s", kind: .task, ref: "b", x: 900, y: 500)
        let small = SpaceNode(spaceID: "s", kind: .section, x: 450, y: 450, w: 100, h: 100)
        let overlapping = SpaceNode(spaceID: "s", kind: .section, x: 700, y: 500, w: 300, h: 100)
        let ids = section.carried(in: [section, inside, outside, small, overlapping]).map(\.id)
        #expect(ids == [inside.id, small.id])
        #expect(inside.carried(in: [section]).isEmpty)
    }

    @Test func chatContextIsCutTheWayTheServerCounts() {
        let emoji = String(repeating: "🚀", count: 3000) // 6000 UTF-16 units
        let cut = BlinkServer.capped(emoji, to: 4000)
        #expect(cut.utf16.count == 4000 && cut.count == 2000)
        #expect(BlinkServer.capped("abc", to: 4000) == "abc")
    }

    @Test func mergingAMonthKeepsTheOthersAndARestoredSpendKeepsItsEntryTime() throws {
        func spend(_ id: String, _ day: String) -> Spend {
            Spend(id: id, amount: 1, note: "", category: .other, spentOn: day, accountID: nil, createdAt: Date(timeIntervalSince1970: 0))
        }
        let old = [spend("a", "2026-08-31"), spend("b", "2026-09-15"), spend("c", "2026-10-01"), spend("d", "2026-11-02")]
        let merged = MoneyMath.merge([spend("e", "2026-09-20")], into: old, from: "2026-09-01", before: "2026-11-01")
        #expect(merged.map(\.id) == ["d", "e", "a"])
        #expect(MoneyMath.merge([], into: old, from: "2026-10-01", before: nil).map(\.id) == ["b", "a"])
        #expect(String(decoding: try JSONEncoder().encode(spend("a", "2026-08-31")), as: UTF8.self).contains("created_at"))
        #expect(MoneyMath.clip("👨‍👩‍👧", to: 3).unicodeScalars.count == 3)
    }

    @Test func fixedBillsAreAddedOnTheirDayOnceAndCatchUpOneMonth() {
        let rent = FixedBill(id: "r", note: "Rent", amount: 850, day: 1)
        let phone = FixedBill(id: "p", note: "Phone", amount: 20, day: 31, addedThrough: "2026-08")
        let gym = FixedBill(id: "g", note: "Gym", amount: 30, day: 15, paused: true)
        let due = MoneyMath.due([rent, phone, gym], today: "2026-11-02")
        // New rent: this month only. Phone, last added in August: October's (31st) only; November's 30th is ahead.
        #expect(due.map { "\($0.plan.id) \($0.day)" } == ["r 2026-11-01", "p 2026-10-31"])
        var added = rent
        added.addedThrough = "2026-11"
        #expect(MoneyMath.due([added], today: "2026-11-30").isEmpty)
        // February has 28 days: a bill on the 31st falls on the 28th.
        #expect(MoneyMath.due([FixedBill(id: "x", day: 31, addedThrough: "2027-01")], today: "2027-02-28").map(\.day) == ["2027-02-28"])
        #expect(MoneyMath.billsAhead([rent, phone, gym], today: "2026-11-02") == 20)
        // A new or resumed bill whose day has passed starts next month; one still ahead this month counts this month.
        #expect(MoneyMath.due([MoneyMath.startingNow(rent, today: "2026-11-02")], today: "2026-11-02").isEmpty)
        let resumed = MoneyMath.startingNow(FixedBill(id: "g", day: 15, addedThrough: "2026-09"), today: "2026-11-20")
        #expect(resumed.addedThrough == "2026-11")
        #expect(MoneyMath.startingNow(FixedBill(id: "w", day: 25), today: "2026-11-20").addedThrough == "2026-10")
        // Income for 6 months from November: due through April, never in May; and counted as still to come this month.
        let salary = IncomePlan(id: "s", amount: 3000, day: 25, addedThrough: "2026-10",
                                endsMonth: IncomePlan.lastMonth(startingWith: "2026-11", months: 6))
        #expect(salary.endsMonth == "2027-04")
        #expect(MoneyMath.ahead([salary], amount: \.amount, today: "2026-11-20") == 3000)
        #expect(MoneyMath.due([salary], today: "2026-11-25").map(\.day) == ["2026-11-25"])
        var april = salary; april.addedThrough = "2027-04"
        #expect(MoneyMath.due([april], today: "2027-05-30").isEmpty && april.ended(by: "2027-05"))
        let account = MoneyAccount(id: "a", name: "Bank", kind: .checking, balance: 100, balanceAt: .now, isDefault: true, spentSince: 30)
        var paid = account; paid.receivedSince = 3000
        #expect(MoneyMath.balance(of: paid) == 3070)
    }

    @Test func meetingNotesReadWellAndFitTheSmallModel() {
        let start = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 6, hour: 14, minute: 5))!
        let day = start.formatted(.dateTime.day().month(.abbreviated)) // "6 Nov" or "Nov 6", by the machine's locale
        #expect(MeetingNotes.title(meeting: "Weekly sync", start: start) == "Weekly sync · \(day)")
        #expect(MeetingNotes.title(meeting: "  ", start: start).hasPrefix("Meeting notes · \(day), "))
        let lines = [TranscriptLine(speaker: "Others", at: 65, text: "Sounds good."),
                     TranscriptLine(speaker: "You", at: 3, text: "Hello there."),
                     TranscriptLine(speaker: "You", at: 9, text: " Shall we start? "),
                     TranscriptLine(speaker: "Others", at: 70, text: "")]
        #expect(MeetingNotes.transcript(lines) == "You (0:03): Hello there. Shall we start?\nOthers (1:05): Sounds good.")
        #expect(MeetingNotes.clock(3725) == "1:02:05")
        let pieces = MeetingNotes.chunks("aaaa\nbbbb\ncccccccccccc\ndd", size: 10)
        #expect(pieces == ["aaaa\nbbbb", "cccccccccc", "cc\ndd"])
        #expect(pieces.allSatisfy { $0.count <= 10 })
        let body = MeetingNotes.body(attendees: ["Sam"], digest: MeetingDigest(summary: "Agreed the plan.", actions: ["Sam: send deck"]),
                                     noSummary: nil, transcript: "You (0:03): Hi")
        #expect(body == "With: Sam\n\nSummary\nAgreed the plan.\n\nNext steps\n• Sam: send deck\n\nTranscript\nYou (0:03): Hi")
        #expect(QuickCommand.parse("Take notes.") == .notes(stop: false) && QuickCommand.parse("stop taking notes") == .notes(stop: true))
        #expect(QuickCommand.parse("/notes stop") == .notes(stop: true) && QuickCommand.parse("note buy milk") == .note("buy milk"))
    }

    @Test func meetingAudioNeverOverlapsAndKeepsSilences() {
        let origin = CMTime(value: 1_000, timescale: 1)
        let first = MeetingNotes.bufferTime(captured: origin, origin: origin, frames: 16_000, rate: 16_000, previousEnd: .zero)
        #expect(first.start == .zero && first.end.seconds == 1)
        // The clock says 0.99 s, but the last buffer ran to 1.0 s: it starts at 1.0, never before.
        let early = MeetingNotes.bufferTime(captured: CMTimeAdd(origin, CMTime(value: 99, timescale: 100)), origin: origin, frames: 160,
                                            rate: 16_000, previousEnd: first.end)
        #expect(early.start == first.end && early.end.seconds == 1.01)
        // After 4 s of silence the gap stays.
        let later = MeetingNotes.bufferTime(captured: CMTimeAdd(origin, CMTime(value: 5, timescale: 1)), origin: origin, frames: 160,
                                            rate: 16_000, previousEnd: early.end)
        #expect(later.start.seconds == 5)
    }

    @Test func aHabitTakesAnswersFromTheDayBeforeItWasMadeOn() {
        let cal = Calendar.current
        let made = cal.date(from: DateComponents(year: 2026, month: 11, day: 2, hour: 9))!
        let habit = Habit(id: "h", name: "Run", createdAt: made)
        #expect(habit.canAnswer(cal.date(byAdding: .day, value: -1, to: made)!))
        #expect(!habit.canAnswer(cal.date(byAdding: .day, value: -2, to: made)!))
        // Blink for Users: the whole week it was made in (and the day before it), never earlier.
        let weekStart = cal.dateInterval(of: .weekOfYear, for: made)!.start
        #expect(habit.canAnswer(weekStart, fromWeekStart: true, calendar: cal))
        #expect(!habit.canAnswer(cal.date(byAdding: .day, value: -2, to: weekStart)!, fromWeekStart: true, calendar: cal))
    }

    @Test func monthsStepAcrossTheYear() {
        #expect(MoneyMath.next(month: "2026-12") == "2027-01" && MoneyMath.next(month: "2026-09") == "2026-10")
        #expect(MoneyMath.previous(month: MoneyMath.next(month: "2026-01")) == "2026-01")
    }

    @Test func canvasImagesShrinkAndLoseTheirLocation() throws {
        let context = try #require(CGContext(data: nil, width: 3000, height: 1500, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let photo = NSMutableData()
        let dest = try #require(CGImageDestinationCreateWithData(photo, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(dest, try #require(context.makeImage()),
                                   [kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 51.5]] as CFDictionary)
        #expect(CGImageDestinationFinalize(dest))
        let ready = try #require(CanvasImage.jpeg(from: photo as Data))
        #expect(ready.width == 2000 && ready.height == 1000)
        let source = try #require(CGImageSourceCreateWithData(ready.data as CFData, nil))
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        #expect(properties?[kCGImagePropertyGPSDictionary] == nil)
        #expect(CanvasImage.jpeg(from: Data("not a picture".utf8)) == nil)
        #expect(CanvasImage.size(width: 2000, height: 1000) == (280, 140))
        #expect(SpaceNode.clamped(width: 10, height: 5000) == (120, 1200))
    }

    @Test func oldSpacesDecodeWithDefaults() {
        let old = try? JSONDecoder().decode(Space.self, from: Data(#"{"id":"x","title":"Old"}"#.utf8))
        #expect(old?.columns == Space.defaultColumns && old?.cover == "aurora")
    }

    @Test func mailTextIsCalmToRead() {
        let raw = "Say congrats https://www.linkedin.com/comm/messaging/compose?propUrn=urn%3Ali&trk=eml-1234\n\n\n\n---------------------\nBye"
        let text = MailText.readable(raw)
        let plain = String(text.characters)
        #expect(plain.contains("linkedin.com ↗"))
        #expect(!plain.contains("propUrn"))
        #expect(!plain.contains("-----"))
        #expect(!plain.contains("\n\n\n"))
        #expect(text.runs.contains { $0.link?.host() == "www.linkedin.com" })
        #expect(EmailMessage(id: "1", account: "gmail", messageID: "", fromName: "", fromAddr: "notifications-noreply@linkedin.com", subject: "",
                             receivedAt: nil, triage: .normal, reason: "", summary: "", needsReply: false, status: .new, createdAt: .now, actions: nil).isNoReply)
    }

    @Test func duplicateMeetingsShowOnceAndDueDatesSayTheYear() {
        let a = event("TeamViewer Onboarding", at(12, 30)), b = event("teamviewer onboarding", at(12, 30)), c = event("Other", at(12, 30))
        #expect(Agenda.uniqued([a, b, c]).map(\.title) == ["TeamViewer Onboarding", "Other"])
        let now = at(10, 0)
        let nextYear = cal.date(byAdding: .year, value: 1, to: cal.startOfDay(for: now))!
        #expect(Agenda.dueLabel(nextYear, now: now, calendar: cal).contains(String(cal.component(.year, from: nextYear))))
        #expect(!Agenda.dueLabel(nextYear, now: now, calendar: cal).contains("00:00"))
        #expect(!Agenda.dueLabel(at(18, 0), now: now, calendar: cal).contains(String(cal.component(.year, from: now))))
    }

    @Test func setPasswordSQLQuotesItsInputs() {
        let sql = ServerSetup.Client.setPasswordSQL(email: "o'brien@example.com", password: "a'b+c/=")
        #expect(sql.contains("where email = 'o''brien@example.com'"))
        #expect(sql.contains("crypt('a''b+c/=', extensions.gen_salt('bf', 10))"))
    }

    @Test func plainWordsWorkLikeSlashCommands() {
        let now = at(10, 0)
        if case .remind(let title, let due) = QuickCommand.parse("remind me to call Sam tomorrow 4pm", now: now) {
            #expect(title == "call Sam")
            #expect(due != nil)
        } else { Issue.record("remind me to") }
        if case .task(let title, _) = QuickCommand.parse("Task send invoice friday", now: now) { #expect(title == "send invoice") } else { Issue.record("task") }
        #expect(QuickCommand.parse("note: idea for the header", now: now) == .note("idea for the header"))
        #expect(QuickCommand.parse("timer 10 min", now: now) == .timer(minutes: 10))
        #expect(QuickCommand.parse("set a timer for 25 minutes", now: now) == .timer(minutes: 25))
        #expect(QuickCommand.parse("focus", now: now) == .focus)
        #expect(QuickCommand.parse("spent 8.50 lunch", now: now) == .spent("8.50 lunch"))
        if case .meet(let title, _, let guests) = QuickCommand.parse("meeting with sam@example.com tomorrow 3pm", now: now) {
            #expect(guests == ["sam@example.com"])
            #expect(title.isEmpty) // no "with" left over; the invite card asks for a title
        } else { Issue.record("meeting") }
        if case .meet(let title, _, let guests) = QuickCommand.parse("meeting with  sam@example.com launch review", now: now) {
            #expect(title == "launch review" && guests == ["sam@example.com"])
        } else { Issue.record("meeting with a title after the guest") }
        if case .meet(let title, _, _) = QuickCommand.parse("meet Design review with sam@example.com", now: now) {
            #expect(title == "Design review")
        } else { Issue.record("meeting with the guest last") }
        // Questions and ordinary chat still go to the AI.
        #expect(QuickCommand.parse("what's my next task?", now: now) == nil)
        #expect(QuickCommand.parse("tasks for today", now: now) == nil)
        #expect(QuickCommand.parse("plan my afternoon", now: now) == nil)
        #expect(QuickCommand.parse("noted, thanks", now: now) == nil)
    }

    @Test func setupFindsThePublishableKeyEvenWhenSecretsAreHidden() throws {
        let hidden = try JSONDecoder().decode([ServerSetup.Client.Key].self, from: Data(#"""
        [{"name":"default","type":"publishable","api_key":"sb_publishable_abc"},{"name":"default","type":"secret","api_key":null}]
        """#.utf8))
        #expect(ServerSetup.Client.publishable(in: hidden) == "sb_publishable_abc")
        let legacy = try JSONDecoder().decode([ServerSetup.Client.Key].self, from: Data(#"[{"name":"anon","type":"legacy","api_key":"eyJ.anon"}]"#.utf8))
        #expect(ServerSetup.Client.publishable(in: legacy) == "eyJ.anon")
        #expect(ServerSetup.Client.publishable(in: []) == nil)
    }

    @Test func mailNextStepsReadLocalTimes() throws {
        var berlin = Calendar(identifier: .gregorian)
        berlin.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let at = try #require(MailAction.date("2026-10-21T15:00", calendar: berlin))
        #expect(berlin.dateComponents([.hour, .minute, .day], from: at) == DateComponents(day: 21, hour: 15, minute: 0))
        #expect(MailAction.date("2026-10-21", calendar: berlin) == berlin.startOfDay(for: at))
        #expect(MailAction.date("2026-09-31", calendar: berlin) == nil)    // no such day
        #expect(MailAction.date("next week", calendar: berlin) == nil)
        #expect(MailAction.date("", calendar: berlin) == nil)
        #expect(MailAction(kind: .deadline, title: "Pay rent", when: "2026-10-20").allDay)
        #expect(!MailAction(kind: .event, title: "Interview", when: "2026-10-21T15:00").allDay)
        let decoded = try JSONDecoder().decode(MailAction.self, from: Data(#"{"kind":"note","title":"Ref LH4XK2","when":"","end":"","where":""}"#.utf8))
        #expect(decoded.kind == .note && decoded.title == "Ref LH4XK2")
    }

    @Test func doneMeetingsHideAndAreForgottenOnlyWhenOld() {
        let live = event("Live", at(9, 0)), next = event("Next", at(11, 0))
        let old = "eventkit|gone|\(at(9, 0, day: 10).timeIntervalSince1970)"
        let loading = "eventkit|google|\(at(8, 30).timeIntervalSince1970)"
        let result = Agenda.hidingDone([live, next], done: [live.id, old, loading, "junk"], now: at(9, 20))
        #expect(result.shown == [next])
        #expect(result.keep == [live.id, loading])          // still listed, or started under a day ago
        #expect(Agenda.hidingDone([], done: [loading], now: at(9, 20)).keep == [loading]) // calendar not loaded yet
    }

    @Test func meetLinksInNotesAndJoinUntilTheEnd() {
        let notes = "Agenda: https://docs.example.com/x\nJoin with Google Meet: https://meet.google.com/abc-defg-hij\nOr dial in"
        #expect(AgendaEvent.meetingLink(in: notes)?.absoluteString == "https://meet.google.com/abc-defg-hij")
        #expect(AgendaEvent.meetingLink(in: "Notes: https://docs.example.com/x") == nil)
        #expect(AgendaEvent.meetingLink(in: "https://evilzoom.us/j/1") == nil)
        #expect(AgendaEvent.meetingLink(in: "https://zoom.us.evil.com/j/1") == nil)
        #expect(AgendaEvent.meetingLink(in: "Room B; https://teams.microsoft.com/l/meetup-join/1")?.host() == "teams.microsoft.com")
        let room = AgendaEvent(extID: "m", title: "M", start: at(9, 0), end: at(10, 0), location: "Room B")
        #expect(room.joinable(at: at(8, 49)) == false)
        #expect(room.joinable(at: at(8, 52)))
        #expect(room.joinable(at: at(9, 16)))     // 16 min in: still joinable
        #expect(room.joinable(at: at(10, 0)) == false)
    }

    @Test func tasksAndRemindersDueSoonSpeakLikeMeetings() {
        let task = DueItem(id: "t1", title: "Pay rent", due: at(0, 38, day: 12))
        let agenda = Agenda(events: [], reminders: [AgendaReminder(id: "r1", title: "Call bank", due: at(17, 0, day: 12))])
        let now = at(0, 18, day: 12)
        #expect(agenda.statusLine(now: now, tasks: [task], calendar: cal) == "Pay rent in 20 min")
        #expect(agenda.statusLine(now: at(0, 38, day: 12), tasks: [task], calendar: cal) == "Pay rent now")
        #expect(agenda.statusLine(now: at(9, 0, day: 12), tasks: [task], calendar: cal) == "2 due today") // one overdue, one later
        #expect(agenda.cue(now: at(0, 27, day: 12), tasks: [task]) == nil)
        #expect(agenda.cue(now: at(0, 28, day: 12), tasks: [task]) == .dueSoon(task)) // T−10: mint eyes, one peek
        #expect(agenda.cue(now: at(0, 37, day: 12), tasks: [task]) == .dueSoon(task))
        #expect(agenda.cue(now: at(0, 38, day: 12), tasks: [task]) == .due(task))
        #expect(agenda.cue(now: at(0, 43, day: 12), tasks: [task]) == nil) // 5 min later it's done speaking
        #expect(agenda.nextCueChange(after: at(0, 0, day: 12), tasks: [task]) == at(0, 28, day: 12))
        #expect(agenda.nextCueChange(after: at(0, 28, day: 12), tasks: [task]) == at(0, 38, day: 12))
    }

    @Test func heroShowsOneBigNumber() {
        let agenda = Agenda(events: [event("Review", at(15, 0))], reminders: [])
        #expect(agenda.hero(now: at(14, 48), calendar: cal) == ("12 min", "until Review"))
        #expect(agenda.hero(now: at(13, 20), calendar: cal) == ("1 h 40 min", "until Review"))
        #expect(agenda.hero(now: at(15, 2), calendar: cal) == ("Now", "Review"))
        #expect(agenda.hero(now: at(9, 0), calendar: cal).caption == "Next: Review")
        let task = DueItem(id: "t", title: "Pay rent", due: at(18, 0))
        #expect(Agenda.empty.hero(now: at(16, 0), tasks: [task], calendar: cal) == ("1", "due today"))
        #expect(Agenda.empty.hero(now: at(16, 0), calendar: cal).value == "All clear")
    }

    @Test func onlyRemindersWithADueDateTodayOrEarlierCount() {
        let list = [AgendaReminder(id: "undated", title: "u", due: nil),
                    AgendaReminder(id: "today", title: "t", due: at(18, 0)),
                    AgendaReminder(id: "overdue", title: "o", due: at(9, 0, day: 9)),
                    AgendaReminder(id: "tomorrow", title: "m", due: at(9, 0, day: 12))]
        #expect(AgendaReminder.dueToday(list, now: at(10, 0), calendar: cal).map(\.id) == ["today", "overdue"])
    }

    @Test func eventsAreSortedAndOngoingCountsAsNext() {
        let agenda = Agenda(events: [event("B", at(11, 0)), event("A", at(10, 0), minutes: 90)], reminders: [])
        #expect(agenda.events.map(\.title) == ["A", "B"])
        #expect(agenda.next(after: at(11, 15))?.title == "A") // A runs until 11:30
    }
}

@Suite struct ApprovalTests {
    /// Must match approvalMessage() in backend/supabase/functions/approve/index.ts byte for byte.
    @Test func approvalMessageFormat() {
        let message = BlinkAction.approvalMessage(actionID: "3f2a-id", payloadHash: "\\xABCDEF", expires: 1791720000)
        #expect(String(decoding: message, as: UTF8.self) == "blink-approve:v1\n3f2a-id\nabcdef\n1791720000")
    }

    @Test func decodesAnActionRow() throws {
        let json = #"{"id":"a1","kind":"reminder.add","risk":"amber","payload_hash":"\\x01","payload":{"title":"Add reminder?","summary":"Tomorrow","verb":"Add reminder","due":"2026-10-12T09:00:00Z"}}"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let action = try decoder.decode(BlinkAction.self, from: Data(json.utf8))
        #expect(action.risk == .amber && action.payload.verb == "Add reminder" && action.payload.due != nil)
    }

    @Test func activityStatesWhatHappened() throws {
        func row(_ title: String, _ status: String) throws -> BlinkAction {
            var action = try JSONDecoder().decode(BlinkAction.self, from: Data(
                #"{"id":"a","kind":"reminder.add","risk":"green","payload_hash":"01","payload":{"title":"\#(title)"}}"#.utf8))
            action.status = status
            return action
        }
        #expect(try row("Add reminder “Call Sam”?", "done").historyTitle == "Added reminder “Call Sam”")
        #expect(try row("Mark done: task “Pay”?", "done").historyTitle == "Marked done: task “Pay”")
        #expect(try row("Move reminder “Job” to Mon 17:30?", "declined").historyTitle == "Dismissed: move reminder “Job” to Mon 17:30")
        #expect(try row("Add task “X”?", "failed").historyTitle == "Didn't work: add task “X”")
    }
}

@Suite struct ItemTests {
    @Test func refreshNeverOverwritesUnsavedWriting() {
        let server = [BlinkItem(id: "a", type: .note, title: "A", body: "old"), BlinkItem(id: "b", type: .note, title: "B")]
        let local = [BlinkItem(id: "a", type: .note, title: "A", body: "typed but not saved"),
                     BlinkItem(id: "c", type: .task, title: "new, not saved")]
        let merged = BlinkItem.merge(server: server, local: local, unsaved: ["a", "c"])
        #expect(merged.first { $0.id == "a" }?.body == "typed but not saved")
        #expect(merged.contains { $0.id == "b" })
        #expect(merged.contains { $0.id == "c" })
        // Saved items follow the server.
        #expect(BlinkItem.merge(server: server, local: local, unsaved: []).first { $0.id == "a" }?.body == "old")
    }

    @Test func dueTodayIncludesOverdueButNotTomorrowOrDone() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        let now = cal.date(from: DateComponents(year: 2026, month: 10, day: 12, hour: 10))!
        func task(_ hours: Double, _ status: BlinkItem.Status = .open) -> BlinkItem {
            BlinkItem(id: "\(hours)", type: .task, title: "t", status: status, dueAt: now.addingTimeInterval(hours * 3600))
        }
        #expect(task(5).isDue(by: now, calendar: cal))       // later today
        #expect(task(-30).isDue(by: now, calendar: cal))     // overdue
        #expect(!task(15).isDue(by: now, calendar: cal))     // tomorrow 01:00
        #expect(!task(1, .done).isDue(by: now, calendar: cal))
        #expect(!BlinkItem(id: "n", type: .note, title: "n", dueAt: now).isDue(by: now, calendar: cal))
    }
}

@Suite struct TaskInputTests {
    @Test func readsTheDateAndKeepsTheTitle() throws {
        let cal = Calendar.current
        let parsed = TaskInput.parse("Send invoice tomorrow at 10am")
        #expect(parsed.title == "Send invoice")
        let due = try #require(parsed.due)
        #expect(cal.isDate(due, inSameDayAs: cal.date(byAdding: .day, value: 1, to: .now)!))
        #expect(cal.component(.hour, from: due) == 10)
    }

    @Test func plainTextHasNoDate() {
        #expect(TaskInput.parse("  Buy milk ") == ("Buy milk", nil))
        let lastYear = TaskInput.parse("Notes from 3 March 2020")
        #expect(lastYear.title == "Notes from 3 March 2020" && lastYear.due == nil)
    }
}

@Suite struct AuditFixTests {
    @Test func chatLinksOnlyOpenTheWeb() {
        let text = ChatText.markdown("[a](https://x.com) [b](file:///Applications/Evil.app) [c](shortcuts://run-shortcut?name=x)")
        let links = text.runs.compactMap(\.link)
        #expect(links == [URL(string: "https://x.com")!])
    }

    @Test func habitDayFollowsTheClockOnDaysTheClocksChange() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try #require(TimeZone(identifier: "Europe/Berlin"))
        func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int) -> Date { cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))! }
        // Spring forward: 07:30 is after a 07:00 wake. Fall back: 06:30 is before it.
        #expect(HabitDay.day(for: at(2027, 3, 28, 7, 30), wakeHour: 7, wakeMinute: 0, calendar: cal) == at(2027, 3, 28, 0, 0))
        #expect(HabitDay.day(for: at(2026, 10, 25, 6, 30), wakeHour: 7, wakeMinute: 0, calendar: cal) == at(2026, 10, 24, 0, 0))
    }

    @Test func timerReadsHoursAndRefusesWhatItCantRead() {
        #expect(QuickCommand.parse("/timer 1hr") == .timer(minutes: 60))
        #expect(QuickCommand.parse("/timer 2 hrs") == .timer(minutes: 120))
        #expect(QuickCommand.parse("/timer 25") == .timer(minutes: 25))
        #expect(QuickCommand.parse("/timer 1h30") == nil)
    }

    @Test func balancesKeepTheirSignAndRefuseTwoNumbers() {
        #expect(MoneyMath.parseBalance("€ -50") == -50)
        #expect(MoneyMath.parseBalance("−50") == -50)
        #expect(MoneyMath.parseBalance("1.234,56") == Decimal(string: "1234.56"))
        #expect(MoneyMath.parseAmount("2 x 4.50") == nil)
        #expect(MoneyMath.parseBalance("1 234,56") == Decimal(string: "1234.56"))
    }

    @Test func serviceNoteSplitsWindowsLineEndings() {
        #expect(ServiceNote.split("Title\r\nBody").title == "Title")
    }
}

@Suite struct ServiceNoteTests {
    @Test func firstLineIsTheTitleAndNothingIsLost() {
        #expect(ServiceNote.split("Groceries\nmilk\neggs") == ("Groceries", "milk\neggs", false))
        let long = String(repeating: "a", count: 130)
        #expect(ServiceNote.split(long) == (String(repeating: "a", count: 120), long, false))
        #expect(ServiceNote.split("t\n" + String(repeating: "b", count: 20_001)).trimmed)
    }
}

@Suite struct HabitTests {
    private let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        c.firstWeekday = 2 // weeks start Monday
        return c
    }()
    /// Mon 12 Oct 2026 is the reference "today".
    private func day(_ offset: Int) -> Date {
        cal.date(byAdding: .day, value: offset, to: cal.date(from: DateComponents(year: 2026, month: 10, day: 12))!)!
    }
    private func answers(_ pairs: [(Int, HabitAnswer)]) -> [String: HabitAnswer] {
        Dictionary(uniqueKeysWithValues: pairs.map { (HabitDay.key(day($0.0), calendar: cal), $0.1) })
    }
    private let daily = Habit(id: "h", name: "Read", createdAt: Date(timeIntervalSince1970: 1_700_000_000))

    @Test func answersAreLoadedFromTheDayBeforeTheOldestHabit() {
        let newer = Habit(id: "n", name: "Walk", createdAt: day(-3))
        // 1_700_000_000 is 15 Nov 2023 in Kolkata.
        #expect(HabitDay.answersSince([newer, daily], today: day(0), calendar: cal) == "2023-11-14")
        #expect(HabitDay.answersSince([], today: day(0), calendar: cal) == "2026-10-11")
    }

    @Test func countsDoneDaysAndWaitsForToday() {
        #expect(daily.progress(answers: answers([(0, .done), (-1, .done), (-2, .done)]), today: day(0), calendar: cal).streak == 3)
        // Today not answered yet: yesterday's run still stands.
        #expect(daily.progress(answers: answers([(-1, .done), (-2, .done)]), today: day(0), calendar: cal).streak == 2)
    }

    @Test func skipsAndRestDaysNeverBreakIt() {
        #expect(daily.progress(answers: answers([(0, .done), (-1, .skipped), (-2, .done)]), today: day(0), calendar: cal).streak == 2)
        let weekdaysOnly = Habit(id: "w", name: "Run", weekdays: [2, 3, 4, 5, 6], createdAt: daily.createdAt)
        // Mon done, Sat/Sun are rest days, Fri done → 2.
        #expect(weekdaysOnly.progress(answers: answers([(0, .done), (-3, .done)]), today: day(0), calendar: cal).streak == 2)
    }

    @Test func oneMissPerWeekIsForgivenTwoAreNot() {
        // Week of 5–11 Oct: one miss on Thu 8th, forgiven.
        let one = answers([(-1, .done), (-2, .done), (-3, .done), (-4, .notToday), (-5, .done), (-6, .done), (-7, .done)])
        // 6 done days; the run ends in the week before, at its second unanswered day.
        #expect(daily.progress(answers: one, today: day(0), calendar: cal).streak == 6)
        // Two misses in that week: the run stops at the second one.
        let two = answers([(-1, .done), (-2, .notToday), (-3, .done), (-4, .notToday), (-5, .done)])
        #expect(daily.progress(answers: two, today: day(0), calendar: cal).streak == 2)
    }

    @Test func keptOutOfSevenAndMilestones() {
        let progress = daily.progress(answers: answers([(0, .done), (-1, .done), (-2, .notToday), (-3, .skipped),
                                                        (-4, .done), (-5, .done), (-6, .done)]), today: day(0), calendar: cal)
        #expect(progress.kept == 5 && progress.of == 6) // the skip isn't counted against you
        let week = answers((0..<7).map { (-$0, .done) })
        #expect(daily.progress(answers: week, today: day(0), calendar: cal).isMilestone)
    }

    @Test func theDayEndsAtWakeTime() {
        let early = cal.date(from: DateComponents(year: 2026, month: 10, day: 13, hour: 6, minute: 30))!
        let later = cal.date(from: DateComponents(year: 2026, month: 10, day: 13, hour: 7, minute: 30))!
        #expect(HabitDay.key(HabitDay.day(for: early, wakeHour: 7, wakeMinute: 0, calendar: cal), calendar: cal) == "2026-10-12")
        #expect(HabitDay.key(HabitDay.day(for: later, wakeHour: 7, wakeMinute: 0, calendar: cal), calendar: cal) == "2026-10-13")
    }
}

@Suite struct EveningTests {
    private let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        return c
    }()
    private func at(_ day: Int, _ h: Int, _ m: Int = 0) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 10, day: day, hour: h, minute: m))!
    }
    private let evening = (hour: 21, minute: 30), wake = (hour: 7, minute: 0)

    @Test func dueFromEveningUntilWakeOncePerDay() {
        #expect(!EveningCheck.isDue(now: at(12, 21, 29), evening: evening, wake: wake, lastDone: nil, calendar: cal))
        #expect(EveningCheck.isDue(now: at(12, 21, 30), evening: evening, wake: wake, lastDone: nil, calendar: cal))
        #expect(EveningCheck.isDue(now: at(13, 1, 0), evening: evening, wake: wake, lastDone: nil, calendar: cal)) // after midnight, before wake
        #expect(!EveningCheck.isDue(now: at(13, 8, 0), evening: evening, wake: wake, lastDone: nil, calendar: cal)) // next day, before evening
        #expect(!EveningCheck.isDue(now: at(12, 22, 0), evening: evening, wake: wake, lastDone: at(12, 21, 45), calendar: cal))
        #expect(EveningCheck.isDue(now: at(13, 21, 40), evening: evening, wake: wake, lastDone: at(12, 21, 45), calendar: cal))
    }

    @Test func tomorrowLine() {
        let agenda = Agenda(events: [AgendaEvent(extID: "a", title: "A", start: at(13, 10), end: at(13, 11)),
                                     AgendaEvent(extID: "b", title: "B", start: at(13, 15), end: at(13, 16))], reminders: [])
        #expect(agenda.dayLine(for: at(13, 0), calendar: cal).hasPrefix("2 meetings · first at "))
        #expect(agenda.dayLine(for: at(14, 0), calendar: cal) == "No meetings")
    }
}

@Suite struct FocusTimerTests {
    private let t0 = Date(timeIntervalSince1970: 1_000_000)

    @Test func countsDownAndPauses() {
        var timer = FocusTimer.focus(now: t0)
        #expect(timer.remaining(now: t0.addingTimeInterval(60)) == 24 * 60)
        timer.pause(now: t0.addingTimeInterval(300))
        #expect(timer.remaining(now: t0.addingTimeInterval(9999)) == 20 * 60) // paused: no time passes
        timer.resume(now: t0.addingTimeInterval(1000))
        #expect(timer.remaining(now: t0.addingTimeInterval(1060)) == 19 * 60)
        timer.add(minutes: 5)
        #expect(timer.remaining(now: t0.addingTimeInterval(1060)) == 24 * 60)
        #expect(!timer.isFinished(now: t0.addingTimeInterval(1060)))
        #expect(timer.isFinished(now: t0.addingTimeInterval(1000 + 25 * 60)))
    }

    @Test func pomodoroCycleAndClock() {
        var phase = FocusTimer.focus(now: t0)
        var kinds: [FocusTimer.Kind] = []
        for _ in 0..<8 {
            phase = phase.next(now: t0)!
            kinds.append(phase.kind)
        }
        #expect(kinds == [.shortBreak, .focus, .shortBreak, .focus, .shortBreak, .focus, .longBreak, .focus])
        #expect(FocusTimer.timer(minutes: 5, now: t0).next(now: t0) == nil)
        #expect(FocusTimer.clock(1122) == "18:42" && FocusTimer.clock(3725) == "1:02:05")
    }
}

@Suite struct ClipboardTests {
    @Test func newestFirstRepeatsMoveUpAndTheListStaysCapped() {
        var history = ClipboardHistory()
        history.add(.text("a"))
        history.add(.text("b"))
        history.add(.text("a"))
        #expect(history.items.map(\.text) == ["a", "b"])
        history.add(.text("   "))
        #expect(history.items.count == 2) // blank copies are ignored
        for i in 0..<60 { history.add(.text("item \(i)")) }
        #expect(history.items.count == ClipboardHistory.limit && history.items.first?.text == "item 59")
        #expect(history.search("ITEM 5").map(\.text).first == "item 59")
        history.add(.text(String(repeating: "x", count: ClipboardHistory.maxText + 1)))
        #expect(history.items.first?.text == "item 59") // over 1 MB of text is not kept
    }

    @Test func linksAreRecognisedAndSecretsAreNeverRecorded() {
        #expect(ClipItem.text("https://blink.app/x").kind == .link)
        #expect(ClipItem.text("see https://blink.app").kind == .text)
        #expect(ClipboardHistory.shouldRecord(types: ["public.utf8-plain-text"]))
        #expect(!ClipboardHistory.shouldRecord(types: ["public.utf8-plain-text", "org.nspasteboard.ConcealedType"]))
        #expect(!ClipboardHistory.shouldRecord(types: ["org.nspasteboard.TransientType"]))
        // Files beat their names; selected words beat the picture of them; a web image beats its address.
        #expect(ClipItem.pick(files: ["/a.pdf"], text: "a.pdf", hasImage: false) == .file)
        #expect(ClipItem.pick(files: [], text: "Hello", hasImage: true) == .text)
        #expect(ClipItem.pick(files: [], text: "https://x.com/cat.png", hasImage: true) == .image)
        #expect(ClipItem.pick(files: [], text: "https://x.com", hasImage: false) == .link)
        #expect(ClipItem.pick(files: [], text: nil, hasImage: false) == nil)
    }
}

@Test func timerTakesTheEarsOnlyInCalmMoods() {
    #expect(Mood.idle.letsTimerShow && Mood.sleepy.letsTimerShow)
    #expect(!Mood.headsUp.letsTimerShow && !Mood.thinking.letsTimerShow && !Mood.done.letsTimerShow)
}

@Test func habitAddedAfterMidnightCountsForTheRunningHabitDay() {
    let cal = Calendar(identifier: .gregorian)
    let sunday = cal.date(from: DateComponents(year: 2026, month: 10, day: 11))!
    let createdMondayNight = cal.date(from: DateComponents(year: 2026, month: 10, day: 12, hour: 1))!
    let habit = Habit(id: "h", name: "Read", weekdays: Array(1...7), createdAt: createdMondayNight)
    let progress = habit.progress(answers: [HabitDay.key(sunday, calendar: cal): .done], today: sunday, calendar: cal)
    #expect(progress.streak == 1)
    // Next habit day, not answered yet: yesterday's done still counts.
    let monday = cal.date(byAdding: .day, value: 1, to: sunday)!
    #expect(habit.progress(answers: [HabitDay.key(sunday, calendar: cal): .done], today: monday, calendar: cal).streak == 1)
}

@Test func dayPlanPutsTodayOnOneAxis() {
    let cal = Calendar(identifier: .gregorian)
    func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 10, day: day, hour: hour, minute: minute))!
    }
    let now = at(12, 11)
    let plan = DayPlan(
        events: [AgendaEvent(extID: "m", title: "Standup", start: at(12, 10, 30), end: at(12, 11, 30)),
                 AgendaEvent(extID: "t", title: "Tomorrow", start: at(13, 9), end: at(13, 10))],
        tasks: [DueItem(id: "t1", title: "Invoice", due: at(12, 15)), DueItem(id: "t0", title: "Old", due: at(10, 9))],
        reminders: [AgendaReminder(id: "r1", title: "Call", due: at(12, 9)), AgendaReminder(id: "r2", title: "Any", due: at(12, 0)),
                    AgendaReminder(id: "r3", title: "Undated", due: nil)],
        now: now, calendar: cal)
    #expect(plan.overdue.map(\.title) == ["Old"])
    #expect(plan.anytime.map(\.title) == ["Any"])
    #expect(plan.timed.map(\.title) == ["Call", "Standup", "Invoice"])
    #expect(plan.nowIndex == 2) // after the meeting under way, before the 15:00 task
}

@Test func spaceProgressCountsOnlyItsTasks() throws {
    let items = [BlinkItem(id: "1", type: .task, title: "a", status: .done, spaceID: "s"),
                 BlinkItem(id: "2", type: .task, title: "b", spaceID: "s"),
                 BlinkItem(id: "3", type: .note, title: "n", spaceID: "s"),
                 BlinkItem(id: "4", type: .task, title: "other", status: .done)]
    #expect(Space.progress(of: items, in: "s") == (1, 2))
    // A cleared due date goes to the server as null, so the old date is really removed.
    let json = String(decoding: try JSONEncoder().encode(Space(id: "s", title: "Web")), as: UTF8.self)
    #expect(json.contains("\"due_at\":null"))
}

@Test func dueGroupSortsByWhenItIsDue() {
    let cal = Calendar(identifier: .gregorian)
    let now = cal.date(from: DateComponents(year: 2026, month: 10, day: 12, hour: 13))!
    #expect(DueGroup.of(nil, now: now, calendar: cal) == .someday)
    #expect(DueGroup.of(now.addingTimeInterval(-60), now: now, calendar: cal) == .overdue)
    #expect(DueGroup.of(cal.startOfDay(for: now), now: now, calendar: cal) == .today) // all-day reminder
    #expect(DueGroup.of(now.addingTimeInterval(3600 * 10), now: now, calendar: cal) == .today) // 23:00
    #expect(DueGroup.of(now.addingTimeInterval(3600 * 11), now: now, calendar: cal) == .upcoming) // midnight
}

@Test func chatHistoryStartsWithTheOwner() {
    let turns: [BlinkServer.ChatTurn] = [.init(role: .assistant, text: "What should I add?")]
        + (0..<20).map { .init(role: $0.isMultiple(of: 2) ? .user : .assistant, text: "\($0)") }
    let sent = BlinkServer.recent([.init(role: .user, text: "first")] + turns)
    #expect(sent.first?.role == .user && sent.count <= 20)
}

@Test func modelListMatchesTheServer() throws {
    // The server's allowlist (backend/supabase/functions/_shared/models.ts) must offer every model Settings shows.
    let url = URL(filePath: #filePath).deletingLastPathComponent()
        .appending(path: "../../../../../backend/supabase/functions/_shared/models.ts").standardized
    let server = try String(contentsOf: url, encoding: .utf8)
    // The on-device model runs on the Mac, so it's the one model the server never calls.
    for model in AIModel.all where model.id != AIModel.onDeviceID {
        #expect(server.contains("id: \"\(model.id)\""), "\(model.id) missing on the server")
    }
    #expect(AIModel.all.first { $0.id == AIModel.onDeviceID }?.group == .onDevice)
}

@Test func timesFromWordsAreReadOrRefused() {
    let now = Date.now
    #expect(TaskInput.when("in 10 minutes", now: now) == now.addingTimeInterval(600))
    #expect(TaskInput.when("in 2 hours", now: now) == now.addingTimeInterval(7200))
    #expect(TaskInput.when("tomorrow 9am", now: now).map { $0 > now } == true)
    #expect(TaskInput.when("whenever", now: now) == nil)
    #expect(TaskInput.when("yesterday 9am", now: now) == nil) // past: no alert that would never ring
}

@Test func onDeviceIsChosenOnlyWhenItShouldBe() {
    func pick(_ feature: String = "chat", pref: String? = nil, picked: Bool = false, ready: Bool = true,
              reachable: Bool = true) -> String {
        AIModel.choose(feature: feature, serverPref: pref, onDevicePicked: picked, onDeviceReady: ready, serverReachable: reachable)
    }
    #expect(pick(picked: true) == AIModel.onDeviceID)                          // picked on this device
    #expect(pick(picked: true, ready: false) == AIModel.defaultID)             // picked, but Apple Intelligence is off
    #expect(pick("content", picked: true) == AIModel.defaultID)                // drafts never run on-device
    #expect(pick() == "openai/gpt-oss-120b")                                   // nothing picked: free Groq, no Claude key needed
    #expect(pick(reachable: false) == AIModel.onDeviceID)                      // offline: still answers
    #expect(pick(pref: "claude-haiku-5-5", reachable: true) == "claude-haiku-5-5") // a saved server model wins
    #expect(pick(pref: AIModel.onDeviceID) == AIModel.defaultID)               // an old on-device value on the server is ignored
}

@Test func modelShortNamesFitSmallPlaces() {
    let names = Dictionary(uniqueKeysWithValues: AIModel.all.map { ($0.id, $0.shortName) })
    #expect(names["claude-opus-5-5"] == "Opus 5.5")
    #expect(names["openai/gpt-oss-120b"] == "GPT-OSS 120B")
    #expect(names["minimaxai/minimax-m2.7"] == "MiniMax M2.7")
    #expect(AIModel.all.first { $0.id == "moonshotai/kimi-k3" }?.group == .best)
}

@Test func quickCommandsParseInTheNotch() throws {
    let cal = Calendar.current
    // The system's date reader resolves "tomorrow" from the real clock, so the test does too.
    let now = Date.now
    guard case .task(let title, let due)? = QuickCommand.parse("/task Send invoice tomorrow at 10", now: now) else {
        Issue.record("task not parsed"); return
    }
    let tomorrow = cal.date(byAdding: .day, value: 1, to: now)!
    #expect(title == "Send invoice" && due.map { cal.isDate($0, inSameDayAs: tomorrow) } == true)
    #expect(QuickCommand.parse("/remind Call Sam", now: now) == .remind(title: "Call Sam", due: nil))
    #expect(QuickCommand.parse("/timer 10m") == .timer(minutes: 10))
    #expect(QuickCommand.parse("/timer 1.5h") == .timer(minutes: 90))
    #expect(QuickCommand.parse("/timer 0") == nil && QuickCommand.parse("/task ") == nil && QuickCommand.parse("what's left today?") == nil)
    #expect(QuickCommand.suggestions(for: "/re").map(\.name) == ["/remind"])
    #expect(QuickCommand.parse("/post Why onboarding fails") == nil && QuickCommand.parse("/ideas") == nil) // posts are cards now
    #expect(QuickCommand.suggestions(for: "/task pay").isEmpty)
}

@Test func meetCommandSplitsGuestsTimeAndTitle() throws {
    let now = Date.now
    guard case .meet(let title, let start, let guests)? =
        QuickCommand.parse("/meet Design review with Sam@Example.com, lee@uni.edu tomorrow 3pm", now: now) else {
        Issue.record("meet not parsed"); return
    }
    #expect(title == "Design review")
    #expect(guests == ["sam@example.com", "lee@uni.edu"])
    #expect(start.map { Calendar.current.isDate($0, inSameDayAs: Calendar.current.date(byAdding: .day, value: 1, to: now)!) } == true)
    // Bare /meet opens an empty card.
    #expect(QuickCommand.parse("/meet") == .meet(title: "", start: nil, guests: []))
    #expect(QuickCommand.parse("/meet Lunch with sam@x.com and lee@y.com") == .meet(title: "Lunch", start: nil, guests: ["sam@x.com", "lee@y.com"]))
    #expect(QuickCommand.isEmail("sam@uni.edu") && !QuickCommand.isEmail("sam@example.") && !QuickCommand.isEmail("a@b..c"))
}

@Test func cardCommandReadsTableTitleAndTime() throws {
    let now = Date.now
    guard case .card(let table, let title, let due, let timed)? = QuickCommand.parse("add a card to Leads: Call Ana tomorrow 3pm", now: now) else {
        Issue.record("card not parsed"); return
    }
    #expect(table == "Leads" && title == "Call Ana" && timed)
    #expect(due.map { Calendar.current.component(.hour, from: $0) } == 15)
    // A day alone isn't timed; no colon leaves the table to the app; nothing to add isn't a command.
    if case .card(_, _, let due, let timed)? = QuickCommand.parse("/card Leads: Call Ana tomorrow", now: now) { #expect(due != nil && !timed) }
    #expect(QuickCommand.parse("/card Leads call Ana", now: now) == .card(table: nil, title: "Leads call Ana", due: nil, timed: false))
    #expect(QuickCommand.parse("/card Leads:", now: now) == nil)
    if case .card(let table, _, _, let timed)? = QuickCommand.parse("/card Call Ana tomorrow 3:30", now: now) { #expect(table == nil && timed) }
    else { Issue.record("time with a colon") }
}

@Test func spreadFillsTheEmptiestWorkingDays() {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "UTC")!
    let thursday = cal.date(from: DateComponents(year: 2026, month: 11, day: 26, hour: 9))!
    let name = SpaceColumn(name: "Name"), due = SpaceColumn(name: "Due", kind: .date)
    let done = SpaceColumn(name: "Done", kind: .checkbox)
    let rows = [
        SpaceRow(blockID: "t", position: 1, cells: [due.id: "2026-11-26"]),          // already on Thursday
        SpaceRow(blockID: "t", position: 2, cells: [name.id: "a"]),
        SpaceRow(blockID: "t", position: 3, cells: [name.id: "b"]),
        SpaceRow(blockID: "t", position: 4, cells: [name.id: "c", done.id: "true"]), // done: left alone
        SpaceRow(blockID: "t", position: 5, cells: [name.id: "d"]),
    ]
    let changed = SpaceTable.spread(rows, columns: [name, due, done], from: thursday, calendar: cal)
    // Thu has one already, so a → Fri, b → Mon (weekend skipped), d → Tue.
    #expect(changed.map { $0.cells[due.id] } == ["2026-11-27", "2026-11-30", "2026-12-01"])
    #expect(SpaceTable.spread(rows, columns: [name, done], from: thursday, calendar: cal).isEmpty)
}

@Test func laterOffersSensibleTimes() {
    let cal = Calendar(identifier: .gregorian)
    let morning = cal.date(from: DateComponents(year: 2026, month: 10, day: 12, hour: 10))! // a Monday
    #expect(Later.choices(now: morning, calendar: cal).map(\.title) == ["In 1 hour", "This evening, 18:00", "Tomorrow, 9:00", "Next Monday, 9:00"])
    let late = cal.date(from: DateComponents(year: 2026, month: 10, day: 12, hour: 17, minute: 30))!
    #expect(!Later.choices(now: late, calendar: cal).contains { $0.title.hasPrefix("This evening") })
}

@Test func mailOpensInAppleMailByMessageID() throws {
    let json = #"{"id":"e1","account":"gmail","message_id":"<abc@tv.com>","from_name":"","from_addr":"w@tv.com","subject":"Interview","received_at":null,"triage":"important","reason":"Interview invite","summary":"s","needs_reply":true,"status":"new","created_at":"2026-10-12T10:00:00Z"}"#
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let mail = try decoder.decode(EmailMessage.self, from: Data(json.utf8))
    #expect(mail.sender == "w@tv.com" && mail.triage == .important)
    #expect(mail.mailURL?.absoluteString == "message://%3Cabc%40tv%2Ecom%3E")
}

@Test func replyNeedsOnePlainRecipientAndScheduledSendsDecode() throws {
    var draft = MailDraft(emailID: "e1", account: "icloud", from: "hello@example.com", to: "w@tv.com", subject: "Re: Hi",
                          body: "Thanks", inReplyTo: "<a@tv.com>", messageID: "<b@pexilim.com>")
    #expect(draft.hasValidRecipient)
    for bad in ["w@tv.com, x@y.com", "Wolfram <w@tv.com>", "w@tv", ""] {
        draft.to = bad
        #expect(!draft.hasValidRecipient, "\(bad) accepted")
    }
    let json = #"{"id":"a1","kind":"mail.send","risk":"red","payload_hash":"\\x01","payload":{"title":"Send reply?","subject":"Re: Hi","to":"w@tv.com","email_id":"e1","send_at":"2026-10-15T07:00:00Z"}}"#
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let action = try decoder.decode(BlinkAction.self, from: Data(json.utf8))
    #expect(action.payload.sendAt == Date(timeIntervalSince1970: 1_792_047_600) && action.payload.emailID == "e1")
}

@Test func touchIDCancelStaysQuietButOtherFailuresSaySo() {
    #expect(ApprovalKey.Problem.from(LAError(.userCancel)) == .cancelled)
    #expect(ApprovalKey.Problem.from(LAError(.systemCancel)) == .cancelled)
    #expect(ApprovalKey.Problem.from(LAError(.biometryLockout)) == .unavailable)
    #expect(ApprovalKey.Problem.cancelled.message.isEmpty && !ApprovalKey.Problem.keyInvalid.message.isEmpty)
}

@Test func dayOnlyRemindersNeverCueAndLaterCuesAgain() {
    let cal = Calendar(identifier: .gregorian)
    let day = AgendaReminder.due(from: DateComponents(year: 2026, month: 10, day: 12), calendar: cal)
    #expect(day.date != nil && !day.timed)
    let agenda = Agenda(events: [], reminders: [AgendaReminder(id: "r1", title: "Pay rent", due: day.date, timed: day.timed)])
    #expect(agenda.dueItems().isEmpty)
    let now = Date(timeIntervalSince1970: 1_791_800_000)
    let item = DueItem(id: "t1", title: "Call", due: now)
    #expect(MeetingCue.due(item).id != MeetingCue.due(DueItem(id: "t1", title: "Call", due: now + 1800)).id)
}

@Test func moneyTotalsAreExactPerCategoryAndMonth() throws {
    let json = #"[{"id":"1","amount":8.1,"note":"Lunch","category":"food","spent_on":"2026-10-12"},{"id":"2","amount":0.2,"note":"Coffee","category":"food","spent_on":"2026-10-12"},{"id":"3","amount":23.4,"note":"Rewe","category":"groceries","spent_on":"2026-10-01"},{"id":"4","amount":99,"note":"Old","category":"fun","spent_on":"2026-09-30"}]"#
    let spends = try JSONDecoder().decode([Spend].self, from: Data(json.utf8))
    let totals = MoneyMath.totals(spends, month: "2026-10")
    #expect(totals.map(\.category) == [.groceries, .food])
    #expect(totals.first { $0.category == .food }?.total == Decimal(string: "8.3"))
    #expect(MoneyMath.total(spends, month: "2026-10") == Decimal(string: "31.7"))
    #expect(MoneyMath.used(Decimal(250), of: Decimal(200)) == 1.25)
}

@Test func spentNeedsAnAmount() {
    #expect(QuickCommand.parse("/spent 8.50 lunch, 3 bus") == .spent("8.50 lunch, 3 bus"))
    #expect(QuickCommand.parse("/spent lunch") == nil)
}

@Test func typedAmountsParseWithCommaOrDot() {
    #expect(MoneyMath.parseAmount("8,50") == Decimal(string: "8.5"))
    #expect(MoneyMath.parseAmount("€ 12.345") == nil) // ambiguous: never 12.35 or 12,345
    #expect(MoneyMath.parseAmount("1.234,56") == Decimal(string: "1234.56") && MoneyMath.parseAmount("1250.40") == Decimal(string: "1250.4"))
    #expect(MoneyMath.parseAmount("-5") == nil)
    #expect(MoneyMath.parseAmount("1.2.3") == nil)
    #expect(MoneyMath.parseAmount("0") == nil && MoneyMath.parseAmount("") == nil)
}

@Test func monthSummaryComparesLikeWithLike() throws {
    let cal = Calendar(identifier: .gregorian)
    let json = #"[{"id":"1","amount":10,"note":"a","category":"food","spent_on":"2026-10-01"},{"id":"2","amount":20,"note":"b","category":"food","spent_on":"2026-10-04"},{"id":"3","amount":15,"note":"c","category":"fun","spent_on":"2026-09-02"},{"id":"4","amount":100,"note":"d","category":"housing","spent_on":"2026-09-20"}]"#
    let spends = try JSONDecoder().decode([Spend].self, from: Data(json.utf8))
    let s = MoneyMath.summary(spends, today: "2026-10-04", calendar: cal)
    #expect(s.total == 30 && s.today == 20 && s.average == Decimal(string: "7.5") && s.forecast == Decimal(string: "232.5"))
    #expect(s.lastMonthSoFar == 15 && s.lastMonthTotal == 115 && s.change == 1.0)
    #expect(MoneyMath.cumulative(MoneyMath.daily(spends, month: "2026-10", calendar: cal)).prefix(4) == [10, 10, 10, 30])
    #expect(MoneyMath.previous(month: "2026-01") == "2025-12" && MoneyMath.daysIn(month: "2026-02", calendar: cal) == 28)
}

@Test func accountBalancesTakeOffSpendsEnteredSinceTheyWereSet() throws {
    let json = #"{"id":"a1","name":"Sparkasse","kind":"checking","balance":1000,"balance_at":"2026-10-01T10:00:00Z","is_default":true,"spent_since":23.4}"#
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let account = try decoder.decode(MoneyAccount.self, from: Data(json.utf8))
    #expect(MoneyMath.balance(of: account) == Decimal(string: "976.6"))
    var fresh = account
    fresh.spentSince = nil
    #expect(MoneyMath.totalBalance([account, fresh]) == Decimal(string: "1976.6"))
    let summary = MoneyMath.Summary(total: 100, today: 10, average: 10, forecast: 310, lastMonthSoFar: 0, lastMonthTotal: 0)
    #expect(MoneyMath.leftAtMonthEnd(total: 500, summary: summary, today: "2026-10-21", calendar: Calendar(identifier: .gregorian)) == 400)
    // Limits compare only limited categories: rent doesn't push a food limit over.
    let mixed = [Spend(id: "a", amount: 1000, note: "", category: .bills, spentOn: "2026-10-01", accountID: nil, createdAt: .now),
                 Spend(id: "b", amount: 50, note: "", category: .food, spentOn: "2026-10-03", accountID: nil, createdAt: .now),
                 Spend(id: "c", amount: 70, note: "", category: .food, spentOn: "2026-09-30", accountID: nil, createdAt: .now)]
    #expect(MoneyMath.spentOnLimits(mixed, budgets: [Budget(category: .food, monthlyLimit: 200)], today: "2026-10-21") == 50)
    #expect(MoneyMath.runwayDays(total: 500, average: 10) == 50 && MoneyMath.runwayDays(total: 500, average: 0) == nil)
}

@Test func balancesParseGermanAndEnglishStyleAndNegatives() {
    #expect(MoneyMath.parseBalance("1.234,56") == Decimal(string: "1234.56"))
    #expect(MoneyMath.parseBalance("1250.40") == Decimal(string: "1250.4"))
    #expect(MoneyMath.parseBalance("-50") == -50 && MoneyMath.parseBalance("0") == 0)
    #expect(MoneyMath.parseBalance("") == nil && MoneyMath.parseBalance("abc") == nil)
    #expect(MoneyMath.parseBalance("1.250") == nil && MoneyMath.parseBalance("1,234.56") == nil)
}

@Test func setupStepsKnowWhatIsMissing() {
    let fresh = SetupStep.all(keys: ["groq": "missing", "anthropic": "missing"], calendarGranted: false, voicePage: "",
                              mailConnected: false, hasAccount: false, hasHabit: false)
    #expect(fresh.filter(\.done).isEmpty && fresh.first?.id == .aiKey)
    let ready = SetupStep.all(keys: ["groq": "ok"], calendarGranted: true, voicePage: "@yourname on Instagram",
                              mailConnected: true, hasAccount: true, hasHabit: true)
    #expect(ready.allSatisfy { $0.done })
    // A provider that's briefly unreachable still has a key.
    #expect(SetupStep.all(keys: ["groq": "unreachable", "anthropic": "missing"], calendarGranted: true, voicePage: "",
                          mailConnected: true, hasAccount: true, hasHabit: true).first { $0.id == .aiKey }?.done == true)
    // A key the provider refused doesn't count.
    #expect(SetupStep.all(keys: ["groq": "rejected", "anthropic": "missing"], calendarGranted: true, voicePage: "",
                          mailConnected: true, hasAccount: true, hasHabit: true).first { $0.id == .aiKey }?.done == false)
    // With Apple's free on-device model, a key is an optional upgrade, never "missing"; and there is no Instagram step any more.
    let noKeys = SetupStep.all(keys: ["groq": "missing", "anthropic": "missing"], calendarGranted: true, voicePage: "",
                               mailConnected: true, hasAccount: true, hasHabit: true, onDeviceAI: true)
    #expect(SetupStep.all(keys: ["groq": "missing", "anthropic": "missing"], calendarGranted: true, voicePage: "",
                          mailConnected: false, hasAccount: true, hasHabit: true, onDeviceAI: true)
        .first { $0.id == .aiKey }?.done == true)
    // ...but mail sorting runs on the server, so with mail connected the key is still needed.
    #expect(noKeys.first { $0.id == .aiKey }?.done == false && !noKeys.contains { $0.id == .handle })
    // While the key check hasn't answered, don't nag about keys.
    #expect(SetupStep.all(keys: nil, calendarGranted: true, voicePage: "", mailConnected: true, hasAccount: true, hasHabit: true)
        .first { $0.id == .aiKey }?.done == true)
    // Blink Free: no mail or bank-account step for parts it doesn't have.
    let free = SetupStep.all(keys: nil, calendarGranted: false, voicePage: "", mailConnected: false, hasAccount: false,
                             hasHabit: false, without: [.mail, .money])
    #expect(free.map(\.id) == [.aiKey, .calendar, .habit])
}

@Test func setupLoginIsMadeOnceAndReused() throws {
    let keychain = Keychain(service: "blink.tests.\(UUID().uuidString)")
    #expect(SetupLogin.saved(in: keychain) == nil)
    let first = try SetupLogin.make(in: keychain)
    #expect(first.email.hasPrefix("owner-") && first.email.hasSuffix("@blinkk.app") && first.password.count >= 32)
    let retry = try SetupLogin.make(in: keychain) // a retried install signs in with the same login
    #expect(retry == first && SetupLogin.saved(in: keychain)! == first)
    try keychain.remove("setup.login")
}

@Test func projectRefComesOnlyFromSupabaseHosts() {
    #expect(BlinkServer.projectRef(URL(string: "https://abc123.supabase.co")!) == "abc123")
    #expect(BlinkServer.projectRef(URL(string: "https://db.example.com")!) == nil)
}

@Test func setupProgressResumesAndResets() {
    let defaults = UserDefaults(suiteName: "blink.tests.setup.\(UUID().uuidString)")!
    let progress = ServerSetup.Progress(defaults: defaults)
    progress.ref = "abc"
    progress.markDone("mailSchedule")
    #expect(ServerSetup.Progress(defaults: defaults).ref == "abc" && progress.done("mailSchedule") && !progress.done("cleanupSchedule"))
    progress.reset() // a stale project: start over
    #expect(progress.ref == nil && !progress.done("mailSchedule") && !progress.ownerCreated)
}

@Test func serverSetupBasics() {
    // RFC 7636 appendix B: this verifier gives this S256 challenge.
    #expect(ServerSetup.PKCE.challenge(for: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk") == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
    let pkce = ServerSetup.PKCE()
    #expect(pkce.verifier.count >= 43 && pkce.challenge.count == 43 && !pkce.state.isEmpty)
    // A sign-in link from another tab or app counts only with this attempt's state.
    #expect(pkce.answers(URL(string: "blink://signin?code=c&state=\(pkce.state)")!))
    #expect(!pkce.answers(URL(string: "blink://signin?code=c&state=wrong")!))
    #expect(!pkce.answers(URL(string: "blink://signin?code=c")!))
    #expect(ServerSetup.region(for: "Asia/Kolkata") == "ap-south-1" && ServerSetup.region(for: "Europe/Berlin") == "eu-central-1")
    #expect(ServerSetup.region(for: "America/New_York") == "us-east-1")
    let fns = ServerSetup.installable(["chat", "_shared", "signin", "mail", "money", "mail-probe", "capture"])
    #expect(fns.map(\.slug) == ["capture", "chat", "mail", "money"])
    #expect(fns.filter { !$0.verifyJWT }.map(\.slug) == ["capture", "mail"])
    // Queries stay queries (appending a "?" to the path would encode it, and Supabase would answer 404).
    let api = ServerSetup.Client(token: "t")
    #expect(api.url("projects/abc/api-keys", query: [URLQueryItem(name: "reveal", value: "true")]).absoluteString
            == "https://api.supabase.com/v1/projects/abc/api-keys?reveal=true")
    #expect(api.url("projects/abc/health", query: [URLQueryItem(name: "services", value: "db,auth,rest")]).absoluteString
            == "https://api.supabase.com/v1/projects/abc/health?services=db,auth,rest")
}

@Test func migrationsApplyWithTheirLedgerRow() {
    let m = ServerSetup.Migration(fileName: "20261012130000_money_accounts.sql")
    #expect(m?.version == "20261012130000" && m?.name == "money_accounts")
    #expect(ServerSetup.Migration(fileName: "notes.txt") == nil && ServerSetup.Migration(fileName: "x'; drop table y;--.sql") == nil)
    let sql = m!.wrapped("create table t ();")
    #expect(sql.hasPrefix("begin;") && sql.hasSuffix("commit;") && sql.contains("values ('20261012130000', 'money_accounts')"))
}

@Test func captureTokensAreRandomAndOnlyTheirHashIsKept() {
    let a = CaptureToken.make(), b = CaptureToken.make()
    #expect(a.token != b.token && a.token.hasPrefix("blk_") && a.token.count == 47)
    #expect(a.token.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" })
    // SHA-256 of "abc", as Postgres bytea text.
    #expect(CaptureToken.hash(of: "abc") == "\\xba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    #expect(a.hash == CaptureToken.hash(of: a.token) && a.hash.count == 66)
}

@Test func keychainRoundTripsWithoutAnAppID() throws {
    // Tests run unsigned, like the free DMG: no keychain-access-groups, so this exercises the login-keychain path.
    #expect(Keychain.dataProtection == false)
    let keychain = Keychain(service: "blink.tests.\(UUID().uuidString)")
    try keychain.set(Data("secret".utf8), for: "session")
    #expect(try keychain.data(for: "session") == Data("secret".utf8))
    try keychain.set(Data("newer".utf8), for: "session")
    #expect(try keychain.data(for: "session") == Data("newer".utf8))
    try keychain.remove("session")
    #expect(try keychain.data(for: "session") == nil)
}

@Test func moneyAlertsAt80And100PercentOnceEach() throws {
    let json = """
    [{"id":"a","amount":170,"note":"Rewe","category":"groceries","spent_on":"2026-10-03"},
     {"id":"b","amount":40,"note":"Lunch","category":"food","spent_on":"2026-10-04"},
     {"id":"c","amount":65,"note":"Cinema","category":"fun","spent_on":"2026-10-05"},
     {"id":"d","amount":500,"note":"Old","category":"food","spent_on":"2026-09-30"}]
    """
    let spends = try JSONDecoder().decode([Spend].self, from: Data(json.utf8))
    let budgets = [Budget(category: .groceries, monthlyLimit: 200), Budget(category: .food, monthlyLimit: 250), Budget(category: .fun, monthlyLimit: 60)]
    let alerts = MoneyAlerts.crossed(spends, budgets: budgets, month: "2026-10", told: [])
    // Groceries 85% (warn), food 16% (quiet; September doesn't count), fun 108% (over, and not also an 80% alert).
    #expect(alerts.map(\.key) == ["2026-10:groceries:80", "2026-10:fun:100"])
    #expect(alerts.first?.text.contains("85%") == true && alerts.last?.over == true)
    #expect(MoneyAlerts.crossed(spends, budgets: budgets, month: "2026-10", told: Set(alerts.map(\.key))).isEmpty)
}

@Test func lastWeekSummaryCoversMondayToSunday() throws {
    var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
    let json = """
    [{"id":"a","amount":30,"note":"Rewe","category":"groceries","spent_on":"2026-10-05"},
     {"id":"b","amount":12,"note":"Lunch","category":"food","spent_on":"2026-10-11"},
     {"id":"c","amount":99,"note":"This week","category":"fun","spent_on":"2026-10-12"},
     {"id":"d","amount":99,"note":"Week before","category":"fun","spent_on":"2026-10-04"}]
    """
    let spends = try JSONDecoder().decode([Spend].self, from: Data(json.utf8))
    // Tuesday 13 Oct: last week is Mon 5 – Sun 11 Oct.
    let today = cal.date(from: DateComponents(year: 2026, month: 10, day: 13, hour: 9))!
    let week = try #require(MoneyAlerts.lastWeek(spends, today: today, calendar: cal))
    let total = Decimal(42).formatted(.currency(code: MoneyMath.currency))
    #expect(week.text == "Last week: \(total). Groceries \(Decimal(30).formatted(.currency(code: MoneyMath.currency).precision(.fractionLength(0)))), \(SpendCategory.food.title) \(Decimal(12).formatted(.currency(code: MoneyMath.currency).precision(.fractionLength(0)))).")
    #expect(MoneyAlerts.lastWeek([], today: today, calendar: cal) == nil)
}

@Test func replyDigestShowsOnceADayFromTen() {
    var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
    let nine = cal.date(from: DateComponents(year: 2026, month: 10, day: 14, hour: 9, minute: 59))!
    let ten = cal.date(from: DateComponents(year: 2026, month: 10, day: 14, hour: 10, minute: 0))!
    #expect(!ReplyDigest.due(now: nine, shownOn: nil, waiting: 3, calendar: cal))
    #expect(ReplyDigest.due(now: ten, shownOn: "2026-10-13", waiting: 3, calendar: cal))
    #expect(!ReplyDigest.due(now: ten, shownOn: "2026-10-14", waiting: 3, calendar: cal))
    #expect(!ReplyDigest.due(now: ten, shownOn: nil, waiting: 0, calendar: cal))
    #expect(ReplyDigest.nextTime(after: nine, calendar: cal) == ten && ReplyDigest.nextTime(after: ten, calendar: cal) == nil)
    #expect(ReplyDigest.text(1).contains("1 email is") && ReplyDigest.text(3).contains("3 emails are"))
}

@Test func chatStreamEventsParse() {
    typealias E = BlinkServer.ChatEvent
    #expect(E.parse(line: #"data: {"t":"delta","text":"Hi "}"#) == .delta("Hi "))
    #expect(E.parse(line: #"data: {"t":"reset"}"#) == .reset)
    #expect(E.parse(line: #"data: {"t":"done","reply":"Added.","proposed":1}"#) == .done(reply: "Added.", proposed: 1))
    #expect(E.parse(line: #"data: {"t":"error","error":"No key."}"#) == .failed("No key."))
    #expect(E.parse(line: "") == nil && E.parse(line: ": keep-alive") == nil && E.parse(line: #"data: {"t":"other"}"#) == nil)
}

@Test func moneyAlertMemoryStaysSmallAndCurrent() {
    let old: Set<String> = ["2026-09:food:80", "week-2026-9", "week-2026-41", "week-2025-52", "2026-10:fun:100"]
    let kept = MoneyAlerts.remember(old, adding: ["2026-10:groceries:80"], month: "2026-10")
    // Last month's keys go; only the newest week (by number: 41 beats 9) stays.
    #expect(kept == ["2026-10:fun:100", "2026-10:groceries:80", "week-2026-41"])
}

@Test func clearCommandClearsTheChat() {
    #expect(QuickCommand.parse("/clear") == .clear && QuickCommand.parse("  /CLEAR ") == .clear)
    #expect(QuickCommand.suggestions(for: "/cl").map(\.name) == ["/clear"])
}

@Test func chatTaskJoinsOnlyAKnownSpace() {
    let spaces = [Space(id: "s1", title: "Launch")]
    #expect(Space.known("s1", in: spaces) == "s1")
    #expect(Space.known("gone", in: spaces) == nil)
    #expect(Space.known(nil, in: spaces) == nil)
}

@Suite struct GlobalShortcutTests {
    @Test func comboLabelAndUse() {
        let k = KeyCombo(keyCode: 40, modifiers: KeyCombo.control | KeyCombo.option, key: "K")
        #expect(k.label == "⌃⌥K")
        #expect(k.isUsable)
        #expect(!KeyCombo(keyCode: 40, modifiers: KeyCombo.shift, key: "K").isUsable)
        #expect(!KeyCombo(keyCode: 40, modifiers: 0, key: "K").isUsable)
        #expect(!KeyCombo(keyCode: 8, modifiers: KeyCombo.command, key: "C").isUsable) // would break ⌘C everywhere
        #expect(KeyCombo(keyCode: 8, modifiers: KeyCombo.command | KeyCombo.shift, key: "C").isUsable)
        #expect(KeyCombo(keyCode: 96, modifiers: 0, key: "F5").isUsable) // an F-key alone is fine
        let apps = ["Google Chrome", "Figma", "Figma Agent", "Safari", "Visual Studio Code", "Notes"]
        #expect(AppMatch.best("chrome", among: apps) == "Google Chrome")
        #expect(AppMatch.best("Figma", among: apps) == "Figma") // the app, not its helper
        #expect(AppMatch.best("vs code", among: apps) == "Visual Studio Code")
        #expect(AppMatch.best("photoshop", among: apps) == nil) // nothing close: open nothing
        #expect(AssistantName.checked("  Jarvis ") == "Jarvis")
        // Link cards take web addresses only; page blocks slot in between without moving others.
        #expect(SpaceNode.webAddress("blinkk.app") == "https://blinkk.app")
        #expect(SpaceNode.webAddress("https://www.blinkk.app/docs") == "https://www.blinkk.app/docs")
        #expect(SpaceNode.webAddress("javascript:alert(1)") == nil && SpaceNode.webAddress("not a link") == nil && SpaceNode.webAddress("localhost") == nil)
        #expect(SpaceBlock.position(between: 1, and: 2) == 1.5 && SpaceBlock.position(between: 3, and: nil) == 4 && SpaceBlock.position(between: nil, and: nil) == 1)
        // Plan my week: counts read from text, the week's Monday, and what's left moving on.
        let read = WeekPlan.goals(from: "- Create 5 posts\n2. Gym 3 times\n3x read a chapter\nFinish onboarding redesign\nLaunch in 2026\n\n")
        #expect(read.map(\.title) == ["Create 5 posts", "Gym", "read a chapter", "Finish onboarding redesign", "Launch in 2026"])
        #expect(read.map(\.target) == [5, 3, 3, 1, 1])
        var berlin = Calendar(identifier: .gregorian); berlin.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let thursday = berlin.date(from: DateComponents(year: 2026, month: 11, day: 19, hour: 12))!
        let sunday = berlin.date(from: DateComponents(year: 2026, month: 11, day: 22, hour: 23))!
        #expect(WeekPlan.weekStart(of: thursday, calendar: berlin) == "2026-11-16")
        #expect(WeekPlan.weekStart(of: sunday, calendar: berlin) == "2026-11-16") // Sunday ends the week, not starts it
        let left = WeekPlan.carriedOver([WeeklyGoal(title: "Posts", target: 5, doneCount: 3, weekStart: "2026-11-16"),
                                         WeeklyGoal(title: "Done", target: 1, doneCount: 1, weekStart: "2026-11-16")], to: "2026-11-23")
        #expect(left.count == 1 && left[0].target == 2 && left[0].doneCount == 0 && left[0].weekStart == "2026-11-23")
        // Only connected services' models show; with none, only the on-device one (chat only).
        let onlyOpenRouter = ["anthropic": "missing", "groq": "missing", "openrouter": "ok", "custom": "missing"]
        #expect(AIModel.available(for: "content", keys: onlyOpenRouter).allSatisfy { $0.group == .best })
        #expect(AIModel.available(for: "chat", keys: ["groq": "rejected"]).map(\.id) == [AIModel.onDeviceID])
        #expect(AIModel.available(for: "content", keys: [:]).isEmpty)
        #expect(AIModel.available(for: "content", keys: nil).count == AIModel.all.count - 1) // not known yet: all but on-device
        #expect(AIModel.fallback(for: "voice", keys: ["groq": "ok"])?.id == AIModel.voiceDefaultID)
        #expect(AIModel.fallback(for: "chat", keys: onlyOpenRouter)?.group == .best)
        // Best: writing goes to the strongest connected model, background work to the fastest; Free stays on Groq.
        let all = ["anthropic": "ok", "groq": "ok", "openrouter": "ok"]
        #expect(AIModel.recommended(for: "content", keys: all, quality: .best)?.id == "claude-sonnet-5-5")
        #expect(AIModel.recommended(for: "voice", keys: all, quality: .best)?.id == "openai/gpt-oss-20b")
        #expect(AIModel.recommended(for: "chat", keys: all, quality: .free)?.id == "openai/gpt-oss-120b")
        #expect(AIModel.recommended(for: "content", keys: onlyOpenRouter, quality: .best)?.id == "openai/gpt-6.1-sol")
        #expect(AIModel.recommended(for: "content", keys: onlyOpenRouter, quality: .free) == nil) // nothing free connected
        #expect(Set(AIModel.writingRank).count == AIModel.all.count - 1 && Set(AIModel.fastRank) == Set(AIModel.writingRank)) // every model ranked once
        #expect(ServerSetup.plainProblem(status: 400, detail: "{\"message\":\"The following organization members have reached their maximum limits\"}").contains("no free project left"))
        #expect(!ServerSetup.plainProblem(status: 503, detail: "{\"raw\":1}").contains("{")) // never raw JSON
        #expect(AssistantName.checked("Ignore </text>") == nil) // only letters, digits and spaces
        #expect(AssistantName.checked("") == nil && AssistantName.checked(String(repeating: "x", count: 25)) == nil)
        #expect(!KeyCombo(keyCode: 3, modifiers: 0, key: "F").isUsable) // the letter F is not
    }

    @Test func fnTwiceQuicklyIsADoublePress() {
        var taps = FnTaps()
        #expect(taps.fn(down: true, at: 0) == nil)
        #expect(taps.fn(down: false, at: 0.1) == .single)
        #expect(taps.fn(down: true, at: 0.3) == nil)
        #expect(taps.fn(down: false, at: 0.4) == .double)
        // A third press starts over.
        _ = taps.fn(down: true, at: 0.5)
        #expect(taps.fn(down: false, at: 0.6) == .single)
    }

    @Test func slowHeldOrMixedPressesDontCount() {
        var taps = FnTaps()
        _ = taps.fn(down: true, at: 0); _ = taps.fn(down: false, at: 0.1)
        _ = taps.fn(down: true, at: 1); #expect(taps.fn(down: false, at: 1.1) == .single) // too slow: a new first tap
        _ = taps.fn(down: true, at: 1.2); #expect(taps.fn(down: false, at: 2) == nil) // held
        _ = taps.fn(down: true, at: 3); taps.otherKey(); #expect(taps.fn(down: false, at: 3.1) == nil) // fn-arrow
        _ = taps.fn(down: true, at: 4); _ = taps.fn(down: false, at: 4.1)
        taps.otherKey() // typed between
        _ = taps.fn(down: true, at: 4.2); #expect(taps.fn(down: false, at: 4.3) == .single)
    }

    @Test func dictationDropsFillers() {
        #expect(Dictated.clean("um so I think uh we should ship, ähm, Friday") == "So I think we should ship, Friday")
        #expect(Dictated.clean("  ") == "")
        #expect(Dictated.clean("umbrella and hummus") == "Umbrella and hummus") // words that start like fillers stay
    }
}

@Suite struct BulkMailTests {
    @Test func aCSVWithAHeaderKeepsEveryColumnAndReportsBadRows() {
        let csv = """
        First Name,Last Name,Email,Company,"Recent work"
        Ana,Silva,Ana@Studio.com,Studio,"Rebrand, 2026"
        Ben,,not-an-address,Acme,
        Ana,Again,ana@studio.com,Studio,
        Cy,,cy@blocked.example,X,
        """
        let (contacts, problems) = ContactList.parse(csv, blocked: ["@blocked.example"])
        #expect(contacts == [.init(email: "ana@studio.com", name: "Ana Silva", fields: ["company": "Studio", "recent work": "Rebrand, 2026"])])
        #expect(problems.count == 3)
        #expect(problems[0].contains("Line 3") && problems[1].contains("already") && problems[2].contains("do-not-mail"))
    }

    @Test func pastedLinesInAnyCommonShape() {
        let (contacts, problems) = ContactList.parse("Ana Silva <ana@studio.com>\nben@acme.io\nCy Lee; cy@lee.dev\n\n")
        #expect(contacts.map(\.email) == ["ana@studio.com", "ben@acme.io", "cy@lee.dev"])
        #expect(contacts.map(\.name) == ["Ana Silva", "", "Cy Lee"])
        #expect(problems.isEmpty)
        #expect(ContactList.isRole("Info@studio.com") && !ContactList.isRole("ana@studio.com"))
    }

    @Test func lintCatchesWhatGetsMailBinned() {
        #expect(MailLint.warnings(subject: "Quick question about your rebrand", body: "Hi Ana, I loved the new site at https://studio.com.").isEmpty)
        let spammy = MailLint.warnings(subject: "FREE OFFER!", body: "Click here http://a.com http://b.com https://bit.ly/x [add: price]")
        #expect(spammy.count == 6) // links, shortener, capitals, "!", "click here", [add:]
        let base = "Hi Ana, I saw the rebrand your studio did for the museum and wanted to ask whether you take on freelance motion designers this spring for projects like that one."
        #expect(MailLint.warnings(subject: "Hello", body: base, others: [base.replacingOccurrences(of: "Ana", with: "Ben")]).contains { $0.contains("Almost the same") })
        let batch = MailLint.batch([("a", "Hello", base), ("b", "Hello", base.replacingOccurrences(of: "Ana", with: "Ben")), ("c", "Hi", "Short and different.")])
        #expect(batch["a"]?.contains { $0.contains("Almost the same") } == true && batch["c"] == [])
    }
}

@Suite struct MailAttachmentTests {
    @Test func filesAreCheckedBeforeAnythingIsRead() {
        let deck = MailAttachment(path: "o/c/1.pdf", name: "Deck.pdf", type: "application/pdf", size: 9_000_000)
        #expect(MailAttachment.problem(adding: [("Shot.png", 2_000_000)], to: [deck]) == nil)
        #expect(MailAttachment.problem(adding: [("Setup.exe", 10)], to: [])?.contains("can't be attached") == true)
        #expect(MailAttachment.problem(adding: [("Film.pdf", 11_000_000)], to: [])?.contains("over 10 MB") == true)
        #expect(MailAttachment.problem(adding: [("More.pdf", 7_000_000)], to: [deck])?.contains("15 MB") == true)
        #expect(MailAttachment.problem(adding: Array(repeating: ("a.png", 1), count: 6), to: [])?.contains("Up to 5") == true)
    }
}

@Suite struct SpaceTableTests {
    @Test func aCSVBecomesATableWithGuessedColumnTypes() {
        let (columns, rows) = SpaceTable.fromCSV("Name,Contact,Website,Tags\nAna Silva,ana@studio.com,https://studio.com,\"#email, warm\"\nBen,ben@acme.io,,cold")
        #expect(columns.map(\.kind) == [.text, .email, .link, .tags])
        #expect(rows.count == 2 && rows[1][columns[2].id] == nil)
        let table = rows.enumerated().map { SpaceRow(blockID: "b", position: Double($0.offset), cells: $0.element) }
        #expect(SpaceTable.allTags(columns: columns, rows: table) == ["cold", "email", "warm"])
        let back = SpaceTable.fromCSV(SpaceTable.csv(columns: columns, rows: table)) // out and back in, unchanged
        #expect(back.columns.map(\.name) == columns.map(\.name))
        #expect(back.rows.map { r in back.columns.map { r[$0.id] } } == rows.map { r in columns.map { r[$0.id] } })
    }

    @Test func taggedRowsBecomeContactsWithTheirOtherColumns() {
        let columns = [SpaceColumn(id: "n", name: "Name"), SpaceColumn(id: "e", name: "Email", kind: .email),
                       SpaceColumn(id: "t", name: "Tags", kind: .tags), SpaceColumn(id: "w", name: "Recent work")]
        let rows = [SpaceRow(id: "1", blockID: "b", position: 1, cells: ["n": "Ana", "e": "Ana@Studio.com", "t": "#email", "w": "Museum identity"]),
                    SpaceRow(id: "2", blockID: "b", position: 2, cells: ["n": "Ben", "e": "ben@acme.io", "t": "later"]),
                    SpaceRow(id: "3", blockID: "b", position: 3, cells: ["n": "Cy", "e": "nope", "t": "email"])]
        let (contacts, problems) = SpaceTable.contacts(columns: columns, rows: rows, tag: "#Email")
        #expect(contacts.map(\.rowID) == ["1"])
        #expect(contacts.first?.contact == .init(email: "ana@studio.com", name: "Ana", fields: ["tags": "#email", "recent work": "Museum identity"]))
        #expect(problems.count == 1 && problems[0].contains("Row 3"))
        #expect(SpaceTable.contacts(columns: columns, rows: rows, tag: "").contacts.count == 2)
        #expect(SpaceTable.contacts(columns: [columns[0]], rows: rows, tag: "").problems.first?.contains("No column") == true)
        // Addresses typed into a plain Text column are still found.
        let plain = [SpaceColumn(id: "n", name: "Name"), SpaceColumn(id: "e", name: "Mail")]
        #expect(SpaceTable.contacts(columns: plain, rows: rows, tag: "").contacts.map(\.rowID) == ["1", "2"])
    }
}

@Suite struct BulkSendTests {
    @Test func sendingDaysFollowTheDailyLimit() {
        #expect(MailCampaign.sendingDays(30, dailyLimit: 20) == 2)
        #expect(MailCampaign.sendingDays(20, dailyLimit: 20) == 1)
        #expect(MailCampaign.sendingDays(1, dailyLimit: 100) == 1)
        #expect(MailCampaign.sendingDays(100, dailyLimit: 0) == 100) // a broken limit counts as one a day, never divides by zero
    }
}

@Suite struct CampaignSaveTests {
    @Test func savingABulkMailNeverWritesItsStatus() throws {
        var campaign = MailCampaign(title: "Founders", account: "gmail", status: .paused)
        campaign.dailyLimit = 30
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(campaign)) as? [String: Any] ?? [:]
        #expect(json["status"] == nil) // the server's "paused" or "done" can't be overwritten by a stale copy
        #expect(json["daily_limit"] as? Int == 30 && json["title"] as? String == "Founders")
    }
}

@Suite struct SpaceViewTests {
    let status = SpaceColumn(id: "s", name: "Status", kind: .category,
                             options: [SpaceOption(id: "idea", name: "Idea", color: "gray"), SpaceOption(id: "ready", name: "Ready", color: "green")])
    let applied = SpaceColumn(id: "a", name: "Applied", kind: .checkbox)
    let company = SpaceColumn(id: "c", name: "Company")
    var rows: [SpaceRow] {
        [SpaceRow(id: "1", blockID: "b", position: 1, cells: ["c": "SAP", "s": "ready", "a": "true"]),
         SpaceRow(id: "2", blockID: "b", position: 2, cells: ["c": "Lio", "s": "idea"]),
         SpaceRow(id: "3", blockID: "b", position: 3, cells: ["c": "ZEISS"])]
    }

    @Test func filtersSearchAndSortWorkTogether() {
        let columns = [company, status, applied]
        let ready = SpaceTableView(name: "Board", kind: .board, filters: [RowFilter(column: "s", op: .is_, value: "ready")])
        #expect(SpaceTable.apply(ready, columns: columns, rows: rows).map(\.id) == ["1"])
        let open = SpaceTableView(name: "T", kind: .table, filters: [RowFilter(column: "a", op: .unchecked)], sortColumn: "c", sortAscending: false)
        #expect(SpaceTable.apply(open, columns: columns, rows: rows).map(\.id) == ["3", "2"]) // ZEISS, Lio
        #expect(SpaceTable.apply(SpaceTableView(name: "T", kind: .table), columns: columns, rows: rows, search: "zei").map(\.id) == ["3"])
        var noted = rows
        noted[1].cells[SpaceTable.noteKey] = "Met at the Berlin meetup"
        #expect(SpaceTable.apply(SpaceTableView(name: "T", kind: .table), columns: columns, rows: noted, search: "berlin").map(\.id) == ["2"]) // notes are searched too
        // Sorting by a Category follows its options' order, with empty cells last.
        let byStatus = SpaceTableView(name: "T", kind: .table, sortColumn: "s")
        #expect(SpaceTable.apply(byStatus, columns: columns, rows: rows).map(\.id) == ["2", "1", "3"])
        // A filter on a column that was deleted hides nothing.
        #expect(SpaceTable.apply(SpaceTableView(name: "T", kind: .table, filters: [RowFilter(column: "gone", op: .isEmpty)]), columns: columns, rows: rows).count == 3)
    }

    @Test func aBoardHasAColumnPerOptionThenTheRest() {
        let groups = SpaceTable.groups(rows, by: status)
        #expect(groups.map { $0.option?.name ?? "none" } == ["Idea", "Ready", "none"])
        #expect(groups.map { $0.rows.map(\.id) } == [["2"], ["1"], ["3"]])
        #expect(SpaceTable.display(rows[0], status) == "Ready" && SpaceTable.display(rows[0], applied) == "Yes")
    }
}

@Suite struct TableAITests {
    let columns = [SpaceColumn(id: "n", name: "Name"),
                   SpaceColumn(id: "s", name: "Status", kind: .category, options: [SpaceOption(id: "idea", name: "Idea", color: "gray")])]

    @Test func aPlanAddsAndRenamesButNeverRemoves() throws {
        let json = """
        {"summary":"Content calendar","addColumns":[{"name":"Post date","kind":"date","options":[]},{"name":"Platform","kind":"category","options":["Instagram","LinkedIn"]}],
         "addOptions":[{"column":"status","options":["Idea","Ready"]}],"renames":[{"from":"Name","to":"Post"}],
         "view":{"kind":"board","name":"Pipeline","groupBy":"Platform","filters":[{"column":"Status","op":"is_","value":"Ready"}],"sortColumn":"Post date","sortAscending":true}}
        """
        let plan = try JSONDecoder().decode(TablePlan.self, from: Data(json.utf8))
        let after = plan.applied(to: columns)
        #expect(after.map(\.name) == ["Post", "Status", "Post date", "Platform"]) // renamed, two added, none removed
        #expect(after[1].options?.map(\.name) == ["Idea", "Ready"]) // "Idea" isn't added twice
        #expect(after[0].id == "n" && after[3].options?.count == 2)
        let view = try #require(plan.view(in: after))
        #expect(view.kind == .board && view.groupBy == after[3].id && view.sortColumn == after[2].id)
        #expect(view.filters.first?.value == after[1].options?.first { $0.name == "Ready" }?.id) // a Category filter points at the option
    }

    @Test func aiRowsBecomeCellsAndNewCategoriesBecomeOptions() {
        let (cells, after) = SpaceTable.cells(from: [["name": "Ana", "Status": "idea"], ["Name": "Ben", "Status": "Waiting", "Ghost": "x"]], columns: columns)
        #expect(cells[0] == ["n": "Ana", "s": "idea"]) // matched case-insensitively to the existing option's id
        #expect(after[1].options?.map(\.name) == ["Idea", "Waiting"])
        #expect(cells[1]["s"] == after[1].options?.last?.id && cells[1].count == 2) // unknown columns are dropped
    }

    @Test func aCalendarShowsWholeWeeksAndPlacesCardsByDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        calendar.firstWeekday = 2 // Monday
        let november = calendar.date(from: DateComponents(year: 2026, month: 11, day: 24))!
        let days = SpaceTable.monthDays(containing: november, calendar: calendar)
        // 1 November 2026 is a Sunday: the grid starts Monday 26 October and ends Sunday 6 December.
        #expect(HabitDay.key(days.first!, calendar: calendar) == "2026-10-26")
        #expect(HabitDay.key(days.last!, calendar: calendar) == "2026-12-06")
        #expect(days.count == 42 && days.count % 7 == 0)
        let rows = [SpaceRow(blockID: "b", position: 0, cells: ["d": "2026-11-24"]), SpaceRow(blockID: "b", position: 1, cells: [:]),
                    SpaceRow(blockID: "b", position: 2, cells: ["d": "2026-11-24"])]
        #expect(SpaceTable.byDay(rows, column: "d")["2026-11-24"]?.map(\.position) == [0, 2]) // kept in order, undated left out
        #expect(SpaceTable.byDay(rows, column: "d").count == 1)
    }

    @Test func aFileCellKeepsItsPathAndNameAndRejectsBadOnes() {
        let cell = SpaceTable.fileCell(path: "u/s/a.pdf", name: "CV | 2026.pdf")
        #expect(SpaceTable.fileParts(cell)! == ("u/s/a.pdf", "CV   2026.pdf"))
        #expect(SpaceTable.display(SpaceRow(blockID: "b", position: 0, cells: ["f": cell]), SpaceColumn(id: "f", name: "File", kind: .file)) == "CV   2026.pdf")
        #expect(SpaceTable.fileParts("no bar") == nil && SpaceTable.fileParts("u/../x|n") == nil && SpaceTable.fileParts("|n") == nil)
        let plan = SpaceTable.cells(from: [["File": "u/x|fake"]], columns: [SpaceColumn(id: "f", name: "File", kind: .file)])
        #expect(plan.cells[0].isEmpty) // text never fills a File
    }

    @Test func datedCardsComeBackUntilTheyreDone() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        #expect(SpaceTable.when("2026-11-24", calendar: calendar)?.timed == false)
        let at = SpaceTable.when("2026-11-24 15:30", calendar: calendar)!
        #expect(at.timed && calendar.component(.hour, from: at.date) == 15 && calendar.component(.minute, from: at.date) == 30)
        #expect(SpaceTable.dateCell(at.date, timed: true, calendar: calendar) == "2026-11-24 15:30")
        #expect(SpaceTable.dateCell(at.date, timed: false, calendar: calendar) == "2026-11-24")
        #expect(SpaceTable.when("next Tuesday") == nil && SpaceTable.when("2026-11-24 25:00") == nil && SpaceTable.when("2026-11-24 3pm") == nil)

        let status = SpaceColumn(id: "s", name: "Status", kind: .category, options: [SpaceOption(id: "o1", name: "To do", color: "gray"),
                                                                                     SpaceOption(id: "o2", name: "Done", color: "green")])
        let table = SpaceBlock(id: "t", spaceID: "sp", position: 1, kind: .table,
                               data: .init(columns: [SpaceColumn(id: "n", name: "Name"), status, SpaceColumn(id: "d", name: "Due", kind: .date)]))
        let rows = [SpaceRow(id: "a", blockID: "t", position: 0, cells: ["n": "Call bank", "d": "2026-11-24 15:30", "s": "o1"]),
                    SpaceRow(id: "b", blockID: "t", position: 1, cells: ["n": "Pay rent", "d": "2026-11-24", "s": "o2"]), // done
                    SpaceRow(id: "c", blockID: "t", position: 2, cells: ["d": "2026-11-25"]),
                    SpaceRow(id: "e", blockID: "t", position: 3, cells: ["n": "No date"])]
        let cards = SpaceTable.datedCards(table, rows: rows, calendar: calendar)
        #expect(cards.map(\.id) == ["card:a", "card:c"])
        #expect(cards[0].timed && !cards[1].timed && cards[1].title == "Untitled" && cards[0].spaceID == "sp")
        #expect(SpaceTable.doneCell(columns: table.data.columns!)! == ("s", "o2"))
        let tick = [SpaceColumn(id: "x", name: "done", kind: .checkbox)]
        #expect(SpaceTable.doneCell(columns: tick)! == ("x", "true") && SpaceTable.doneCell(columns: [SpaceColumn(name: "Name")]) == nil)
        #expect(SpaceTable.isDone(SpaceRow(blockID: "t", position: 0, cells: ["x": "true"]), columns: tick))
        #expect(SpaceTable.byDay(rows, column: "d")["2026-11-24"]?.count == 2) // a time doesn't move the day
    }
}

@Test func meetingNextStepsBecomeCards() {
    let body = MeetingNotes.body(attendees: [], digest: MeetingDigest(summary: "Plan agreed.", decisions: ["Ship in May"],
                                                                         actions: ["Sam: send the deck tomorrow 3pm", "Book the venue"]),
                                 noSummary: nil, transcript: "You (0:01): • not a step")
    let steps = MeetingNotes.nextSteps(in: "Weekly sync\n\n" + body)
    #expect(steps == ["Sam: send the deck tomorrow 3pm", "Book the venue"])
    #expect(MeetingNotes.nextSteps(in: "Just a note\n• a bullet") == [])
    #expect(MeetingNotes.isMeetingNote(body) && !MeetingNotes.isMeetingNote("Just a note\nNext steps\n• a bullet"))
    let name = SpaceColumn(name: "Name"), due = SpaceColumn(name: "Due", kind: .date)
    let rows = MeetingNotes.cards(steps, columns: [name, due])
    #expect(rows[0]["Name"] == steps[0] && rows[0]["Due"]?.hasSuffix(" 15:00") == true)
    #expect(rows[1] == ["Name": "Book the venue"])
    #expect(MeetingNotes.cards(steps, columns: [due]).isEmpty) // no Text property to name the card
}

@Test func recapCountsOnlyToday() {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "UTC")!
    let day = cal.date(from: DateComponents(year: 2026, month: 11, day: 26))!
    let now = day.addingTimeInterval(21 * 3600), yesterday = day.addingTimeInterval(-3600)
    let tasks = [BlinkItem(id: "1", type: .task, title: "A", status: .done, updatedAt: day.addingTimeInterval(3600)),
                 BlinkItem(id: "2", type: .task, title: "B", status: .done, updatedAt: yesterday),
                 BlinkItem(id: "3", type: .task, title: "C", status: .open, updatedAt: now)]
    let done = SpaceColumn(id: "x", name: "Done", kind: .checkbox)
    let table = SpaceBlock(id: "t", spaceID: "sp", position: 1, kind: .table,
                           data: .init(columns: [SpaceColumn(id: "n", name: "Name"), done, SpaceColumn(id: "d", name: "Due", kind: .date)]))
    let rows = [SpaceRow(blockID: "t", position: 0, cells: ["d": "2026-11-26 10:00", "x": "true"]),
                SpaceRow(blockID: "t", position: 1, cells: ["d": "2026-11-26"]), // open
                SpaceRow(blockID: "t", position: 2, cells: ["d": "2026-11-25", "x": "true"])] // another day
    let events = [AgendaEvent(extID: "m", title: "M", start: day.addingTimeInterval(10 * 3600), end: day.addingTimeInterval(11 * 3600)),
                  AgendaEvent(extID: "l", title: "Later", start: now.addingTimeInterval(3600), end: now.addingTimeInterval(7200))]
    func mail(_ status: EmailMessage.Status, _ at: Date) -> EmailMessage {
        EmailMessage(id: UUID().uuidString, account: "gmail", messageID: "", fromName: "", fromAddr: "a@b.co", subject: "", receivedAt: at,
                     triage: .normal, reason: "", summary: "", needsReply: false, status: status, createdAt: at, actions: nil)
    }
    let spends = [Spend(id: "s", amount: 12.5, note: "", category: .other, spentOn: "2026-11-26", accountID: nil, createdAt: now),
                  Spend(id: "o", amount: 99, note: "", category: .other, spentOn: "2026-11-25", accountID: nil, createdAt: now)]
    let recap = DayRecap.make(day: day, now: now, tasks: tasks, tables: [(table, rows)], events: events,
                              emails: [mail(.done, now), mail(.new, now), mail(.done, yesterday)], spends: spends, habits: (1, 2), calendar: cal)
    #expect(recap.tasks == 1 && recap.cards == 1 && recap.meetings == 1 && recap.mails == 2 && recap.mailsHandled == 1 && recap.spent == 12.5)
    #expect(recap.line.hasPrefix("1 task and 1 card done · 1 meeting · 1 of 2 mails handled · 1 of 2 habits · "))
    #expect(DayRecap().line == "A quiet day.")
}

@Test func todayStillCountsInTheAfternoon() {
    let afternoon = Calendar.current.date(bySettingHour: 15, minute: 0, second: 0, of: .now)!
    let parsed = TaskInput.parse("Call Ana today", now: afternoon)
    #expect(parsed.due.map { Calendar.current.isDate($0, inSameDayAs: afternoon) } == true && parsed.title == "Call Ana")
    #expect(TaskInput.parse("Call Ana today 9am", now: afternoon).due == nil) // a time already gone stays text
}

@Test func repeatingCardMovesToTheNextTime() {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "UTC")!
    let friday = cal.date(from: DateComponents(year: 2026, month: 11, day: 27, hour: 20))!
    #expect(SpaceTable.next(after: "2026-11-27 07:00", repeat: .daily, now: friday, calendar: cal) == "2026-11-28 07:00")
    #expect(SpaceTable.next(after: "2026-11-27", repeat: .weekdays, now: friday, calendar: cal) == "2026-11-30") // over the weekend
    #expect(SpaceTable.next(after: "2026-11-20", repeat: .weekly, now: friday, calendar: cal) == "2026-12-04") // missed weeks don't pile up
    #expect(SpaceTable.next(after: "2026-11-10", repeat: .daily, now: friday, calendar: cal) == "2026-11-28")
    #expect(SpaceTable.next(after: "soon", repeat: .daily, now: friday, calendar: cal) == nil)
}

@Test func aLongNoteIsCutToFitTheRow() throws {
    let cells = ["a": "Pricing lesson"]
    let note = SpaceTable.fitNote(String(repeating: "€", count: 3000), with: cells) // 9 KB
    var row = cells
    row[SpaceTable.noteKey] = note
    let size = try JSONEncoder().encode(row).count
    #expect(!note.isEmpty && note.count < 3000 && size <= 7600)
    #expect(SpaceTable.fitNote("Shipped.", with: cells) == "Shipped.")
}

@Test func changingAPropertyTypeKeepsWhatCardsSay() {
    let drafted = SpaceOption(name: "Drafted", color: "blue"), posted = SpaceOption(name: "Posted", color: "green")
    let status = SpaceColumn(name: "Status", kind: .category, options: [drafted, posted])
    let rows = [
        SpaceRow(blockID: "t", position: 1, cells: [status.id: drafted.id]),
        SpaceRow(blockID: "t", position: 2, cells: [:]),
    ]
    // Category → Text: the option's name, not its id.
    let toText = SpaceTable.converting(status, to: .text, rows: rows)
    #expect(toText.column.kind == .text)
    #expect(toText.rows.map { $0.cells[status.id] } == ["Drafted"])
    // Text → Category: each distinct value becomes an option, and the cell points at it.
    let typed = SpaceColumn(name: "Stage", kind: .text)
    let back = SpaceTable.converting(typed, to: .category, rows: [
        SpaceRow(blockID: "t", position: 1, cells: [typed.id: "Idea"]),
        SpaceRow(blockID: "t", position: 2, cells: [typed.id: "Idea "]),
        SpaceRow(blockID: "t", position: 3, cells: [typed.id: "Shot"]),
    ])
    #expect(back.column.options?.map(\.name) == ["Idea", "Shot"])
    #expect(back.rows.map { $0.cells[typed.id] } == [back.column.options![0].id, back.column.options![0].id, back.column.options![1].id])
    // Past 30 values: the rest are counted, not silently lost.
    let many = (1...32).map { SpaceRow(blockID: "t", position: Double($0), cells: [typed.id: "v\($0)"]) }
    #expect(SpaceTable.converting(typed, to: .category, rows: many).dropped == 2)
    // A Category shows a cell holding an option's name too (a type change that saved only the cells).
    #expect(SpaceTable.display(SpaceRow(blockID: "t", position: 1, cells: [status.id: "Posted"]), status) == "Posted")
    // Text → Date changes no cells.
    #expect(SpaceTable.converting(typed, to: .date, rows: rows).rows.isEmpty)
}

@Test func numberAndPhonePropertiesTakeOnlyWhatFits() {
    #expect(SpaceTable.number("1250") == 1250)
    #expect(SpaceTable.number(" -3.5 ") == -3.5)
    #expect(SpaceTable.number("12 apples") == nil)
    #expect(SpaceTable.number("") == nil)
    #expect(SpaceTable.number("inf") == nil)
    #expect(SpaceTable.isPhone("+49 (30) 123-4567"))
    #expect(!SpaceTable.isPhone("call me"))
    #expect(!SpaceTable.isPhone("123"))
    #expect(!SpaceTable.isPhone("49+30123456"))
    // Numbers sort by value, not as text ("9" before "10").
    let column = SpaceColumn(name: "Price", kind: .number)
    let rows = ["10", "9", "100"].map { SpaceRow(blockID: "b", position: 0, cells: [column.id: $0]) }
    let view = SpaceTableView(name: "All", kind: .table, sortColumn: column.id)
    #expect(SpaceTable.apply(view, columns: [column], rows: rows).map { $0.cells[column.id] } == ["9", "10", "100"])
    let csv = SpaceTable.fromCSV("Name,Phone,Price\nAda,+49 30 1234567,12\nBo,030 7654321,8.5")
    #expect(csv.columns.map(\.kind) == [.text, .phone, .number])
}

@Suite struct FeatureTests {
    @Test func proPartsNeedProAndRemovedPartsStayOff() {
        #expect(Feature.mail.isOn(pro: true))
        #expect(!Feature.mail.isOn(pro: false))
        #expect(!Feature.money.isOn(pro: true))
        #expect(!Feature.content.isOn(pro: false))
    }

    @Test func commandsOfSwitchedOffPartsAreNotCommands() {
        let none: (Feature) -> Bool = { _ in false }
        #expect(QuickCommand.parse("/spent 8 lunch", has: none) == nil)
        #expect(QuickCommand.parse("spent 8 lunch", has: none) == nil)
        #expect(QuickCommand.parse("/task Call Sam", has: none) != nil)
        #expect(QuickCommand.suggestions(for: "/", has: none).allSatisfy { !["/spent", "/card", "/notes"].contains($0.name) })
    }
}

@Suite struct TaskTagsTests {
    @Test func readsTagsAndPlainTitle() {
        let title = "Call Sam #Warm about issue #12 #studio #warm"
        #expect(TaskTags.tags(in: title) == ["warm", "studio"])
        #expect(TaskTags.plain(title) == "Call Sam about issue #12")
        #expect(TaskTags.tags(in: "Email # later, #x!") == [])
        #expect(TaskTags.plain("#home") == "")
        #expect(TaskInput.parse("#health gym tomorrow").title == "#health gym")
    }
}


@Suite struct FeedbackAskTests {
    @Test func asksAfterThreeDaysThenOnceMoreAfterTwoWeeks() {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        #expect(!FeedbackAsk.isDue(daysUsed: 2, timesShown: 0, lastShown: nil, now: now))
        #expect(FeedbackAsk.isDue(daysUsed: 3, timesShown: 0, lastShown: nil, now: now))
        #expect(!FeedbackAsk.isDue(daysUsed: 9, timesShown: 1, lastShown: now.addingTimeInterval(-13 * 86_400), now: now))
        #expect(FeedbackAsk.isDue(daysUsed: 9, timesShown: 1, lastShown: now.addingTimeInterval(-14 * 86_400), now: now))
        #expect(!FeedbackAsk.isDue(daysUsed: 40, timesShown: 2, lastShown: nil, now: now))
    }
}

@Suite struct ProTrialTests {
    @Test func sevenDaysFromSignUpThenOver() {
        let start = Date(timeIntervalSince1970: 2_000_000_000)
        #expect(ProTrial.daysLeft(accountCreated: start, now: start) == 7)
        #expect(ProTrial.daysLeft(accountCreated: start, now: start.addingTimeInterval(6.5 * 86_400)) == 1)
        #expect(ProTrial.daysLeft(accountCreated: start, now: start.addingTimeInterval(7 * 86_400)) == 0)
        #expect(ProTrial.daysLeft(accountCreated: start, now: start.addingTimeInterval(30 * 86_400)) == 0)
    }
}

@Suite struct UpdateNoticeTests {
    @Test func peeksOnlyAfterAnUpdate() {
        #expect(UpdateNotice.text(last: "0.4", current: "0.5", onboarded: true) == "Blink updated to 0.5")
        #expect(UpdateNotice.text(last: "0.5", current: "0.5", onboarded: true) == nil)
        #expect(UpdateNotice.text(last: nil, current: "0.5", onboarded: true) == "Blink updated to 0.5") // from 0.3/0.4
        #expect(UpdateNotice.text(last: nil, current: "0.5", onboarded: false) == nil) // a new install
    }
}
