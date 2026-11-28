import XCTest
@testable import Itacare

private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    try JSONDecoder().decode(type, from: Data(json.utf8))
}

final class ClubModelTests: XCTestCase {
    func testPriceAndLimitText() throws {
        let free = try decode(Club.self, #"{"id":"1","name":"A","is_paid":false}"#)
        XCTAssertEqual(free.priceText, "Gratuito")
        XCTAssertEqual(free.limitText, "Ilimitadas")
        let paid = try decode(Club.self, #"{"id":"2","name":"B","is_paid":true,"price":29.9,"member_limit":40}"#)
        XCTAssertTrue(paid.priceText.contains("29,90"))
        XCTAssertEqual(paid.limitText, "40 membros")
    }

    func testClubWithoutIDFails() {
        XCTAssertThrowsError(try decode(Club.self, #"{"name":"sem id"}"#))
    }

    func testMessageProfilesAsObjectOrArray() throws {
        let object = try decode(ClubMessage.self, #"{"id":"1","user_id":"ABC","content":"oi","profiles":{"full_name":"Ana"}}"#)
        XCTAssertEqual(object.authorName, "Ana")
        XCTAssertEqual(object.userID, "abc")
        let array = try decode(ClubMessage.self, #"{"id":"2","user_id":"abc","content":"oi","profiles":[{"full_name":"Bia"}]}"#)
        XCTAssertEqual(array.authorName, "Bia")
        let none = try decode(ClubMessage.self, #"{"id":"3","user_id":"abc","content":"oi","profiles":null}"#)
        XCTAssertNil(none.authorName)
    }

    func testMemberAndPhotoDecoding() throws {
        let member = try decode(ClubMember.self, #"{"user_id":"U1","profiles":{"full_name":"Caio","avatar_url":"https://x/a.png"}}"#)
        XCTAssertEqual(member.name, "Caio")
        XCTAssertEqual(member.avatarURL, "https://x/a.png")
        let photo = try decode(ClubPhoto.self, #"{"id":"p","user_id":"U1","image_url":"https://x/p.jpg"}"#)
        XCTAssertEqual(photo.imageURL, "https://x/p.jpg")
        XCTAssertThrowsError(try decode(ClubPhoto.self, #"{"id":"p","user_id":"U1"}"#))
    }

    func testReportTarget() {
        let message = ReportTarget.clubMessage(id: "m", authorID: "u", clubID: "c")
        XCTAssertEqual(message.type, "club_message")
        XCTAssertEqual(message.contentID, "m")
        XCTAssertEqual(message.reportedUserID, "u")
        XCTAssertEqual(message.clubID, "c")
        let user = ReportTarget.user(id: "u")
        XCTAssertEqual(user.type, "user")
        XCTAssertNil(user.clubID)
    }
}

private final class MockClubRepository: ClubRepository, @unchecked Sendable {
    var clubsResult: [Club] = []
    var mine: Set<String> = []
    var count = 0
    var messagesResult: [ClubMessage] = []
    var joined: [String] = []
    var sent: [String] = []
    var failJoin = false

    func clubs() async throws -> [Club] { clubsResult }
    func myClubIDs(userID: String) async throws -> Set<String> { mine }
    func memberCount(clubID: String) async throws -> Int { count }
    func join(clubID: String, userID: String) async throws {
        if failJoin { throw ClubError.clubFull }
        joined.append(clubID)
    }
    func messages(clubID: String) async throws -> [ClubMessage] { messagesResult }
    func send(clubID: String, userID: String, content: String) async throws { sent.append(content) }
    func members(clubID: String) async throws -> [ClubMember] { [] }
    func photos(clubID: String) async throws -> [ClubPhoto] { [] }
    func uploadPhoto(clubID: String, userID: String, jpeg: Data) async throws {}
}

private final class MockModeration: ModerationRepository, @unchecked Sendable {
    var blocked: Set<String> = []
    var reports: [(ReportTarget, ReportReason)] = []
    func blockedUserIDs(userID: String) async throws -> Set<String> { blocked }
    func block(userID: String, blockedID: String) async throws { blocked.insert(blockedID) }
    func unblock(userID: String, blockedID: String) async throws { blocked.remove(blockedID) }
    func report(userID: String, target: ReportTarget, reason: ReportReason) async throws { reports.append((target, reason)) }
}

private struct MockXP: XPAwarding {
    var result = XPAward(awarded: true, amount: 20)
    func award(action: String, reference: String?) async -> XPAward { result }
}

private struct PayingAvailable: ClubPaying {
    var isAvailable: Bool { true }
    func pay(for club: Club) async throws {}
}

@MainActor
final class ClubsViewModelTests: XCTestCase {
    private let open = Club(id: "open", name: "Aberto")
    private let paid = Club(id: "paid", name: "Pago", isPaid: true, price: 10)
    private let tiny = Club(id: "tiny", name: "Pequeno", memberLimit: 2)

    private func make(mine: Set<String> = [], payer: ClubPaying = UnavailableClubPayer())
        -> (ClubsViewModel, MockClubRepository, MockModeration) {
        let repo = MockClubRepository()
        repo.clubsResult = [open, paid, tiny]
        repo.mine = mine
        let moderation = MockModeration()
        return (ClubsViewModel(repository: repo, moderation: moderation, xp: MockXP(), payer: payer), repo, moderation)
    }

    func testLoadPutsMyClubsFirst() async {
        let (model, _, _) = make(mine: ["tiny"])
        await model.load(userID: "u")
        XCTAssertEqual(model.state, .loaded)
        XCTAssertEqual(model.sortedClubs.map(\.id), ["tiny", "open", "paid"])
    }

    func testPaidClubIsBlockedWithoutPayment() async {
        let (model, repo, _) = make()
        await model.load(userID: "u")
        let joined = await model.join(paid, userID: "u")
        XCTAssertFalse(joined)
        XCTAssertTrue(repo.joined.isEmpty)
        XCTAssertEqual(model.notice, "Clubes pagos chegam em breve ao app.")
    }

    func testPaidClubJoinsWhenPayerAvailable() async {
        let (model, repo, _) = make(payer: PayingAvailable())
        await model.load(userID: "u")
        let joined = await model.join(paid, userID: "u")
        XCTAssertTrue(joined)
        XCTAssertEqual(repo.joined, ["paid"])
    }

    func testFullClubRejectsJoin() async {
        let (model, repo, _) = make()
        repo.count = 2
        await model.load(userID: "u")
        let joined = await model.join(tiny, userID: "u")
        XCTAssertFalse(joined)
        XCTAssertEqual(model.notice, "Este clube está lotado.")
    }

    func testJoinOpenClubAwardsXP() async {
        let (model, repo, _) = make()
        await model.load(userID: "u")
        let joined = await model.join(open, userID: "u")
        XCTAssertTrue(joined)
        XCTAssertEqual(repo.joined, ["open"])
        XCTAssertTrue(model.isMember(open))
        XCTAssertEqual(model.notice, "Parabéns! Você entrou no clube. +20 XP")
    }

    func testNonMemberOnlySeesInfoTab() async {
        let (model, _, _) = make(mine: ["open"])
        await model.load(userID: "u")
        XCTAssertEqual(model.detail(for: paid, userID: "u").availableTabs, [.info])
        XCTAssertEqual(model.detail(for: open, userID: "u").availableTabs.count, 4)
    }
}

@MainActor
final class ClubDetailViewModelTests: XCTestCase {
    private func make() async -> (ClubDetailViewModel, MockClubRepository, MockModeration) {
        let club = Club(id: "c", name: "Clube")
        let repo = MockClubRepository()
        repo.clubsResult = [club]
        repo.mine = ["c"]
        repo.messagesResult = [ClubMessage(id: "1", userID: "me", content: "meu"),
                               ClubMessage(id: "2", userID: "bad", content: "ofensivo"),
                               ClubMessage(id: "3", userID: "ok", content: "legal")]
        let moderation = MockModeration()
        let parent = ClubsViewModel(repository: repo, moderation: moderation, xp: MockXP())
        await parent.load(userID: "ME")
        return (parent.detail(for: club, userID: "ME"), repo, moderation)
    }

    func testSendTrimsAndRejectsEmptyOrTooLong() async {
        let (model, repo, _) = await make()
        model.draft = "   "
        XCTAssertFalse(model.canSend)
        model.draft = String(repeating: "a", count: ClubDetailViewModel.maxMessageLength + 1)
        XCTAssertFalse(model.canSend)
        model.draft = "  oi  "
        XCTAssertTrue(model.canSend)
        await model.send()
        XCTAssertEqual(repo.sent, ["oi"])
        XCTAssertEqual(model.draft, "")
    }

    func testBlockHidesUserContentAndPersists() async {
        let (model, _, moderation) = await make()
        await model.loadMessages()
        XCTAssertEqual(model.messages.count, 3)
        await model.block("BAD")
        XCTAssertEqual(model.messages.map(\.userID), ["me", "ok"])
        XCTAssertTrue(moderation.blocked.contains("bad"))
    }

    func testCannotBlockYourself() async {
        let (model, _, moderation) = await make()
        await model.block("me")
        XCTAssertTrue(moderation.blocked.isEmpty)
    }

    func testBlockedListIsLoadedOnRefresh() async {
        let (model, _, moderation) = await make()
        moderation.blocked = ["bad"]
        model.tab = .chat
        await model.refresh()
        XCTAssertEqual(model.messages.map(\.userID), ["me", "ok"])
    }

    func testReportIsForwarded() async {
        let (model, _, moderation) = await make()
        let target = ReportTarget.clubMessage(id: "2", authorID: "bad", clubID: "c")
        await model.report(target, reason: .spam)
        XCTAssertEqual(moderation.reports.count, 1)
        XCTAssertEqual(moderation.reports.first?.0, target)
        XCTAssertEqual(moderation.reports.first?.1, .spam)
    }

    func testIsOwnIgnoresCase() async {
        let (model, _, _) = await make()
        XCTAssertTrue(model.isOwn("ME"))
        XCTAssertFalse(model.isOwn("other"))
    }
}
