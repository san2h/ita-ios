import XCTest
@testable import Itacare

private final class FakeEvents: EventRepository, @unchecked Sendable {
    var list: [AppEvent] = []
    var ticket: EventTicket?
    var liked = false, following = false
    var failToggle = false
    var checkInResult: EventTicket? = EventTicket(id: "t1", status: "used", price: 0)
    var checkIns = 0

    func events() async throws -> [AppEvent] { list }
    func myTicket(eventID: String, userID: String) async throws -> EventTicket? { ticket }
    func likeCount(eventID: String) async throws -> Int { 3 }
    func followCount(eventID: String) async throws -> Int { 2 }
    func isLiked(eventID: String, userID: String) async throws -> Bool { liked }
    func isFollowing(eventID: String, userID: String) async throws -> Bool { following }
    func setLiked(_ liked: Bool, eventID: String, userID: String) async throws { if failToggle { throw URLError(.badURL) }; self.liked = liked }
    func setFollowing(_ following: Bool, eventID: String, userID: String) async throws { if failToggle { throw URLError(.badURL) }; self.following = following }
    func checkIn(eventID: String, userID: String) async throws -> EventTicket? { checkIns += 1; return checkInResult }
}

private final class EventXP: XPAwarding, @unchecked Sendable {
    var calls: [(String, String?)] = []
    func award(action: String, reference: String?) async -> XPAward { calls.append((action, reference)); return XPAward(awarded: true, amount: 50) }
}

private let sampleNow: Date = EventCalendar.date(from: "2026-12-05")!.addingTimeInterval(3600 * 14)

final class EventModelTests: XCTestCase {
    func testDecodesAndRejectsIncomplete() throws {
        let ok = try JSONDecoder().decode(AppEvent.self, from: Data(#"{"id":"e1","title":"Show","date":"2026-12-05","category":"SHOW","is_free":false,"price":"30,5"}"#.utf8))
        XCTAssertEqual(ok.dateText, "2026-12-05")
        XCTAssertEqual(ok.category, "show")
        XCTAssertFalse(ok.isFree)
        XCTAssertEqual(ok.price, 30.5)
        XCTAssertEqual(ok.rewardXP, 50)
        XCTAssertThrowsError(try JSONDecoder().decode(AppEvent.self, from: Data(#"{"id":"e1","title":"Sem data"}"#.utf8)))
    }

    func testCalendarGridStartsOnTheRightWeekday() {
        // 01/12/2026 é uma terça-feira → 2 espaços (domingo, segunda) antes do dia 1.
        let grid = EventCalendar.grid(for: EventCalendar.date(from: "2026-12-15")!)
        XCTAssertEqual(grid.prefix(2).compactMap { $0 }.count, 0)
        XCTAssertNotNil(grid[2])
        XCTAssertEqual(grid.compactMap { $0 }.count, 31)
    }

    func testQRParsing() {
        XCTAssertEqual(EventCheckInRules.eventID(fromQR: "https://itacare.app/event/ABC-1"), "abc-1")
        XCTAssertEqual(EventCheckInRules.eventID(fromQR: "abc-1"), "abc-1")
        XCTAssertNil(EventCheckInRules.eventID(fromQR: "https://evil.com/event/abc"))
        XCTAssertNil(EventCheckInRules.eventID(fromQR: "https://itacare.app/checkin/abc"))
        XCTAssertNil(EventCheckInRules.eventID(fromQR: ""))
    }
}

@MainActor
final class EventsViewModelTests: XCTestCase {
    func testMonthFilteringAndDaySelection() async {
        let repo = FakeEvents()
        repo.list = [AppEvent(id: "a", title: "A", dateText: "2026-12-05"), AppEvent(id: "b", title: "B", dateText: "2026-12-20"),
                     AppEvent(id: "c", title: "C", dateText: "2027-01-02")]
        let model = EventsViewModel(repository: repo, xp: EventXP(), now: { sampleNow })
        await model.load()
        XCTAssertEqual(model.displayed.map(\.id), ["a", "b"])
        model.selectedDay = EventCalendar.date(from: "2026-12-20")
        XCTAssertEqual(model.displayed.map(\.id), ["b"])
        XCTAssertTrue(model.hasEvent(on: EventCalendar.date(from: "2026-12-05")!))
        model.shiftMonth(1)
        XCTAssertNil(model.selectedDay)
        XCTAssertEqual(model.displayed.map(\.id), ["c"])
    }

    func testCheckInRequiresRightCodeAndTodayThenAwardsXP() async {
        let repo = FakeEvents(); let xp = EventXP()
        let event = AppEvent(id: "ev1", title: "Feira", dateText: "2026-12-05", isFree: true)
        let model = EventDetailViewModel(event: event, userID: "u", repository: repo, xp: xp, now: { sampleNow })
        await model.checkIn(qr: "outro")
        XCTAssertEqual(model.checkInResult, .wrongCode)
        XCTAssertEqual(repo.checkIns, 0)
        await model.checkIn(qr: "https://itacare.app/event/ev1")
        XCTAssertEqual(model.checkInResult, .success(xp: 50))
        XCTAssertEqual(xp.calls.first?.0, "ATTEND_EVENT")
        XCTAssertEqual(xp.calls.first?.1, "ev1")
        XCTAssertEqual(model.ticket?.isUsed, true)
    }

    func testCheckInOnAnotherDayIsRefused() async {
        let repo = FakeEvents()
        let event = AppEvent(id: "ev1", title: "Feira", dateText: "2026-12-06", isFree: true)
        let model = EventDetailViewModel(event: event, userID: "u", repository: repo, xp: EventXP(), now: { sampleNow })
        await model.checkIn(qr: "ev1")
        XCTAssertEqual(model.checkInResult, .notToday)
        XCTAssertEqual(repo.checkIns, 0)
    }

    func testAlreadyCheckedInDoesNotAward() async {
        let repo = FakeEvents(); repo.checkInResult = nil
        let xp = EventXP()
        let model = EventDetailViewModel(event: AppEvent(id: "ev1", title: "F", dateText: "2026-12-05"), userID: "u", repository: repo, xp: xp, now: { sampleNow })
        await model.checkIn(qr: "ev1")
        XCTAssertEqual(model.checkInResult, .alreadyDone)
        XCTAssertTrue(xp.calls.isEmpty)
    }

    func testPaidEventsCannotBeCheckedInByScan() async {
        let repo = FakeEvents()
        let model = EventDetailViewModel(event: AppEvent(id: "ev1", title: "Show", dateText: "2026-12-05", isFree: false, price: 40), userID: "u", repository: repo, xp: EventXP(), now: { sampleNow })
        await model.checkIn(qr: "ev1")
        XCTAssertNil(model.checkInResult)
        XCTAssertEqual(repo.checkIns, 0)
    }

    func testLikeAndFollowUpdateCounts() async {
        let repo = FakeEvents()
        let model = EventDetailViewModel(event: AppEvent(id: "ev1", title: "F", dateText: "2026-12-05"), userID: "u", repository: repo, xp: EventXP())
        await model.load()
        XCTAssertEqual(model.likes, 3)
        await model.toggleLike()
        XCTAssertTrue(model.isLiked); XCTAssertEqual(model.likes, 4)
        await model.toggleFollow()
        XCTAssertTrue(model.isFollowing); XCTAssertEqual(model.followers, 3)
        repo.failToggle = true
        await model.toggleLike()
        XCTAssertTrue(model.isLiked)
        XCTAssertNotNil(model.notice)
    }

    func testGuestCannotInteract() async {
        let repo = FakeEvents()
        let model = EventDetailViewModel(event: AppEvent(id: "ev1", title: "F", dateText: "2026-12-05"), userID: nil, repository: repo, xp: EventXP(), now: { sampleNow })
        await model.toggleLike()
        await model.checkIn(qr: "ev1")
        XCTAssertFalse(model.isLiked)
        XCTAssertNil(model.checkInResult)
    }
}
