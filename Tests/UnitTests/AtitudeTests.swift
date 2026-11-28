import XCTest
@testable import Itacare

private final class FakeAtitude: AtitudeRepository, @unchecked Sendable {
    var itemsByKind: [AtitudeKind: [AtitudeItem]] = [:]
    var failItems = false
    var tally = PollTally(options: [PollOption(id: "a", text: "A"), PollOption(id: "b", text: "B")], votes: [])
    var voteFails = false
    var votes: [(String, String)] = []
    var membership: LeagueMembership = .none
    var joined: [String] = []

    func items(_ kind: AtitudeKind) async throws -> [AtitudeItem] {
        if failItems { throw URLError(.notConnectedToInternet) }
        return itemsByKind[kind] ?? []
    }
    func photos(kind: AtitudeKind, itemID: String) async throws -> [URL] { [URL(string: "https://x.test/1.jpg")!] }
    func pollTally(pollID: String) async throws -> PollTally { tally }
    func vote(pollID: String, optionID: String, userID: String) async throws {
        if voteFails { throw URLError(.badServerResponse) }
        votes.append((pollID, optionID))
        tally = PollTally(options: tally.options, votes: tally.votes + [PollVote(optionID: optionID, userID: userID)])
    }
    func leagueRanking(leagueID: String) async throws -> [LeagueAthlete] { [] }
    func leagueMembership(leagueID: String, userID: String) async throws -> LeagueMembership { membership }
    func requestToJoin(leagueID: String, userID: String, chessUsername: String) async throws { joined.append(chessUsername) }
}

final class AtitudeModelTests: XCTestCase {
    func testItemDecoding() throws {
        let item = try JSONDecoder().decode(AtitudeItem.self, from: Data(#"{"id":7,"title":"Mutirão","status":"Ativo","banner_url":"https://x.test/b.jpg","category":"Meio Ambiente"}"#.utf8))
        XCTAssertEqual(item.id, "7")
        XCTAssertEqual(item.category, "Meio Ambiente")
        XCTAssertNotNil(item.bannerURL)
        XCTAssertThrowsError(try JSONDecoder().decode(AtitudeItem.self, from: Data(#"{"id":1}"#.utf8)))
    }

    func testTableNamesMatchWeb() {
        XCTAssertEqual(AtitudeKind.allCases.map(\.table), ["leagues", "projects", "polls", "crowdfundings", "campaigns"])
        XCTAssertEqual(AtitudeKind.votacoes.photoForeignKey, "poll_id")
        XCTAssertEqual(AtitudeKind.vaquinhas.photoTable, "crowdfunding_photos")
    }

    func testPollOpenRules() {
        let now = EventCalendar.date(from: "2026-12-05")!.addingTimeInterval(3600 * 20)
        XCTAssertTrue(PollRules.isOpen(AtitudeItem(id: "1", title: "t", status: "Aberta", endDateText: "2026-12-05"), now: now))
        XCTAssertFalse(PollRules.isOpen(AtitudeItem(id: "1", title: "t", status: "Aberta", endDateText: "2026-12-04"), now: now))
        XCTAssertFalse(PollRules.isOpen(AtitudeItem(id: "1", title: "t", status: "Encerrada"), now: now))
        XCTAssertTrue(PollRules.isOpen(AtitudeItem(id: "1", title: "t", status: "Aberta"), now: now))
    }

    func testTally() {
        let a = PollOption(id: "a", text: "A"), b = PollOption(id: "b", text: "B")
        let t = PollTally(options: [a, b], votes: [PollVote(optionID: "a", userID: "1"), PollVote(optionID: "a", userID: "2"), PollVote(optionID: "b", userID: "3")])
        XCTAssertEqual(t.total, 3)
        XCTAssertEqual(t.percent(for: a), 67)
        XCTAssertEqual(t.myVote("3"), "b")
        XCTAssertNil(t.myVote("9"))
        XCTAssertEqual(PollTally(options: [a], votes: []).percent(for: a), 0)
    }

    func testChessUsername() {
        XCTAssertEqual(LeagueJoinRules.cleanUsername("  magnus_c-1 "), "magnus_c-1")
        XCTAssertNil(LeagueJoinRules.cleanUsername("ab"))
        XCTAssertNil(LeagueJoinRules.cleanUsername("com espaço"))
        XCTAssertNil(LeagueJoinRules.cleanUsername("a<script>"))
    }
}

@MainActor
final class AtitudeViewModelTests: XCTestCase {
    func testLoadsPerKindAndCaches() async {
        let repo = FakeAtitude()
        repo.itemsByKind[.projetos] = [AtitudeItem(id: "p", title: "P")]
        let model = AtitudeViewModel(repository: repo)
        model.kind = .projetos
        await model.load(.projetos)
        XCTAssertEqual(model.items.map(\.id), ["p"])
        repo.itemsByKind[.projetos] = []
        await model.load(.projetos)
        XCTAssertEqual(model.items.count, 1)
        await model.load(.projetos, force: true)
        XCTAssertTrue(model.items.isEmpty)
    }

    func testFailureIsReported() async {
        let repo = FakeAtitude(); repo.failItems = true
        let model = AtitudeViewModel(repository: repo)
        await model.load(.ligas)
        XCTAssertTrue(model.hasFailed)
    }

    func testVotingOnceOnly() async {
        let repo = FakeAtitude()
        let poll = AtitudeItem(id: "poll", title: "Votação", status: "Aberta")
        let model = AtitudeDetailViewModel(kind: .votacoes, item: poll, userID: "u1", repository: repo)
        await model.load()
        XCTAssertTrue(model.canVote)
        await model.vote(PollOption(id: "a", text: "A"))
        XCTAssertEqual(model.myVote, "a")
        XCTAssertFalse(model.canVote)
        await model.vote(PollOption(id: "b", text: "B"))
        XCTAssertEqual(repo.votes.count, 1)
    }

    func testGuestAndClosedPollCannotVote() async {
        let repo = FakeAtitude()
        let guest = AtitudeDetailViewModel(kind: .votacoes, item: AtitudeItem(id: "p", title: "t", status: "Aberta"), userID: nil, repository: repo)
        await guest.vote(PollOption(id: "a", text: "A"))
        XCTAssertTrue(repo.votes.isEmpty)
        let closed = AtitudeDetailViewModel(kind: .votacoes, item: AtitudeItem(id: "p", title: "t", status: "Encerrada"), userID: "u", repository: repo)
        XCTAssertFalse(closed.canVote)
    }

    func testJoinLeague() async {
        let repo = FakeAtitude()
        let model = AtitudeDetailViewModel(kind: .ligas, item: AtitudeItem(id: "l", title: "Liga", status: "Inscrições Abertas"), userID: "u", repository: repo)
        await model.load()
        await model.requestToJoin(chessUsername: "x y")
        XCTAssertTrue(repo.joined.isEmpty)
        XCTAssertNotNil(model.message)
        await model.requestToJoin(chessUsername: "magnus")
        XCTAssertEqual(repo.joined, ["magnus"])
        XCTAssertEqual(model.membership, .pending)
        XCTAssertFalse(model.canRequestToJoin)
    }
}
