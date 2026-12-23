import XCTest
@testable import Itacare

final class XPLevelTests: XCTestCase {
    func testLevelBoundaries() {
        XCTAssertEqual(XPLevel.level(for: 0).name, "Visitante")
        XCTAssertEqual(XPLevel.level(for: 99).name, "Visitante")
        XCTAssertEqual(XPLevel.level(for: 100).name, "Explorador")
        XCTAssertEqual(XPLevel.level(for: 699).name, "Itacarézin")
        XCTAssertEqual(XPLevel.level(for: 700).name, "Itacaré")
        XCTAssertEqual(XPLevel.level(for: 1500).name, "Itacarézeiro")
        XCTAssertEqual(XPLevel.level(for: 500_000).name, "Itacarézeiro")
    }

    func testNextLevelAndProgress() {
        XCTAssertEqual(XPLevel.next(after: 50)?.name, "Explorador")
        XCTAssertNil(XPLevel.next(after: 2_000))
        XCTAssertEqual(XPLevel.progress(for: 0), 0, accuracy: 0.001)
        XCTAssertEqual(XPLevel.progress(for: 200), 0.5, accuracy: 0.001) // 100...300
        XCTAssertEqual(XPLevel.progress(for: 2_000), 1)
    }
}

final class UserProfileDecodingTests: XCTestCase {
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }

    func testDecodesLenientNumbersAndFlags() throws {
        let profile = try decode(UserProfile.self, """
        {"id": "abc", "full_name": "Ana", "xp": "120", "itacoins": 33.0, "is_verified": true,
         "verification_requested": "false", "user_type": null, "x_link": "@ana"}
        """)
        XCTAssertEqual(profile.fullName, "Ana")
        XCTAssertEqual(profile.xp, 120)
        XCTAssertEqual(profile.itacoins, 33)
        XCTAssertTrue(profile.isVerified)
        XCTAssertFalse(profile.verificationRequested)
        XCTAssertNil(profile.userType)
        XCTAssertEqual(profile.xLink, "@ana")
    }

    func testMissingFieldsFallBackToDefaults() throws {
        let profile = try decode(UserProfile.self, #"{"id": "abc"}"#)
        XCTAssertEqual(profile.xp, 0)
        XCTAssertEqual(profile.itacoins, 0)
        XCTAssertFalse(profile.isVerified)
    }

    func testTransactionDecodingAndSign() throws {
        let tx = try decode(ItacoinTransaction.self, """
        {"id": 5, "amount": -20, "type": "spend", "description": "Cupom", "created_at": "2026-11-28T03:40:54.123456+00:00"}
        """)
        XCTAssertEqual(tx.id, "5")
        XCTAssertEqual(tx.amount, -20)
        XCTAssertFalse(tx.isCredit)
        XCTAssertNotNil(tx.createdAt)
        XCTAssertThrowsError(try decode(ItacoinTransaction.self, #"{"amount": 1}"#))
    }

    func testNetworkingResult() throws {
        let ok = try decode(NetworkingResult.self, #"{"success": true, "message": "Conectados!"}"#)
        XCTAssertTrue(ok.success)
        let failed = try decode(NetworkingResult.self, #"{"success": false}"#)
        XCTAssertFalse(failed.success)
        XCTAssertFalse(failed.message.isEmpty)
    }

    func testEditsValidationAndTrimming() {
        var edits = ProfileEdits(profile: nil, fallbackName: "Ana")
        XCTAssertTrue(edits.isValid)
        edits.fullName = "   "
        XCTAssertFalse(edits.isValid)
        edits.fullName = "  Ana  "
        edits.bio = " oi "
        XCTAssertEqual(edits.trimmed.fullName, "Ana")
        XCTAssertEqual(edits.trimmed.bio, "oi")
    }

    func testEditsEncodeWithSnakeCaseColumns() throws {
        let data = try JSONEncoder().encode(ProfileEdits(profile: UserProfile(id: "1", fullName: "Ana", xLink: "@a"), fallbackName: "x"))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: String])
        XCTAssertEqual(object["full_name"], "Ana")
        XCTAssertEqual(object["x_link"], "@a")
        XCTAssertEqual(object["chess_username"], "")
    }
}

final class InviteLinkTests: XCTestCase {
    private let id = "11111111-2222-3333-4444-555555555555"

    func testURLUsesWebInviteRoute() {
        XCTAssertEqual(InviteLink.url(for: id.uppercased()).absoluteString, "https://app.maisitacare.io/invite/\(id)")
    }

    func testParsesScannedValues() {
        XCTAssertEqual(InviteLink.userID(fromScanned: "https://itacare.app/invite/\(id)"), id)
        XCTAssertEqual(InviteLink.userID(fromScanned: " \(id.uppercased()) "), id)
        XCTAssertEqual(InviteLink.userID(fromScanned: "https://itacare.app/invite/\(id)?ref=x"), id)
        XCTAssertNil(InviteLink.userID(fromScanned: "https://exemplo.com/qualquer-coisa"))
        XCTAssertNil(InviteLink.userID(fromScanned: "123"))
        XCTAssertNil(InviteLink.userID(fromScanned: ""))
    }

    func testInviteCodeFromName() {
        XCTAssertEqual(InviteLink.code(forName: "João Silva"), "joao+iTA")
        XCTAssertEqual(InviteLink.code(forName: "Marina Costa"), "marina+iTA")
        XCTAssertEqual(InviteLink.code(forName: ""), "+iTA")
    }

    func testInviteMessageCarriesCodeAndDownloadLink() {
        let message = InviteLink.message(code: "ana+iTA")
        XCTAssertTrue(message.contains("ana+iTA"))
        XCTAssertTrue(message.contains(AppConfig.appDownloadURL.absoluteString))
    }

    func testQRCodeGeneration() {
        XCTAssertNotNil(QRCodeImage.make(from: AppConfig.appDownloadURL.absoluteString))
    }
}

private final class MockProfileRepository: ProfileRepository, @unchecked Sendable {
    var profileResult: Result<UserProfile?, Error> = .success(UserProfile(id: "u1", fullName: "Ana Lima", xp: 150))
    var transactionsResult: Result<[ItacoinTransaction], Error> = .success([ItacoinTransaction(id: "t", amount: 10)])
    var statsResult: Result<SocialStats, Error> = .success(SocialStats(friends: 2, followers: 3, following: 4))
    var requestsResult: Result<[FriendRequest], Error> = .success([FriendRequest(id: "r", senderID: "s", name: "Bia", avatarURL: nil)])
    var connectResult: Result<NetworkingResult, Error> = .success(NetworkingResult(success: true, message: "Conectados!"))
    private(set) var inviteCodes: [String] = []
    private(set) var connected: [(String, String)] = []
    private(set) var responded: [(String, Bool)] = []
    private(set) var verificationRequests = 0

    func profile(userID: String) async throws -> UserProfile? { try profileResult.get() }
    func transactions(userID: String) async throws -> [ItacoinTransaction] { try transactionsResult.get() }
    func socialStats(userID: String) async throws -> SocialStats { try statsResult.get() }
    func pendingRequests(userID: String) async throws -> [FriendRequest] { try requestsResult.get() }
    func save(userID: String, edits: ProfileEdits) async throws {}
    func uploadAvatar(userID: String, jpeg: Data) async throws -> String { "https://x/avatar.jpg" }
    func requestVerification(userID: String) async throws { verificationRequests += 1 }
    func setInviteCode(userID: String, code: String) async throws {
        inviteCodes.append(code)
        // Como o banco: o código gravado volta nas próximas leituras do perfil.
        if case var .success(stored?) = profileResult {
            stored.inviteCode = code
            profileResult = .success(stored)
        }
    }
    func respond(toRequest id: String, accept: Bool) async throws { responded.append((id, accept)) }
    func connect(scannerID: String, ownerID: String) async throws -> NetworkingResult {
        connected.append((scannerID, ownerID))
        return try connectResult.get()
    }
}

@MainActor
final class ProfileViewModelTests: XCTestCase {
    private struct Boom: Error {}
    private let me = "aaaaaaaa-0000-0000-0000-000000000001"
    private let other = "bbbbbbbb-0000-0000-0000-000000000002"

    func testLoadFillsEverythingAndSetsInviteCodeOnce() async {
        let repo = MockProfileRepository()
        let model = ProfileViewModel(repository: repo)
        await model.load(userID: me)
        XCTAssertEqual(model.displayName, "Ana Lima")
        XCTAssertEqual(model.level.name, "Explorador")
        XCTAssertEqual(model.xpToNextLevel, 150)
        XCTAssertEqual(model.stats.friends, 2)
        XCTAssertEqual(model.requests.count, 1)
        XCTAssertEqual(model.transactions.count, 1)
        XCTAssertEqual(repo.inviteCodes, ["ana+iTA"])
        XCTAssertEqual(model.friendQRText, "https://app.maisitacare.io/invite/\(me)")
        await model.load(userID: me)
        XCTAssertEqual(repo.inviteCodes.count, 1, "não regrava o mesmo código")
    }

    func testBlocksAreIndependent() async {
        let repo = MockProfileRepository()
        repo.transactionsResult = .failure(Boom())
        repo.statsResult = .failure(Boom())
        let model = ProfileViewModel(repository: repo)
        await model.load(userID: me)
        XCTAssertEqual(model.displayName, "Ana Lima")
        XCTAssertTrue(model.transactions.isEmpty)
        XCTAssertEqual(model.requests.count, 1)
    }

    func testFallbackNameWhenProfileHasNone() async {
        let repo = MockProfileRepository()
        repo.profileResult = .success(UserProfile(id: "u1"))
        let model = ProfileViewModel(repository: repo)
        await model.load(userID: me, fallbackName: "visitante")
        XCTAssertEqual(model.displayName, "visitante")
    }

    func testConnectRejectsInvalidAndOwnQR() async {
        let repo = MockProfileRepository()
        let model = ProfileViewModel(repository: repo)
        await model.load(userID: me)
        await model.connect(scanned: "https://exemplo.com")
        XCTAssertEqual(model.notice, "Esse QR Code não é de um perfil +iTA.")
        await model.connect(scanned: InviteLink.url(for: me).absoluteString)
        XCTAssertEqual(model.notice, "Você não pode se conectar com você mesmo!")
        XCTAssertTrue(repo.connected.isEmpty)
    }

    func testConnectSuccessAndFailure() async {
        let repo = MockProfileRepository()
        let model = ProfileViewModel(repository: repo)
        await model.load(userID: me)
        await model.connect(scanned: InviteLink.url(for: other).absoluteString)
        XCTAssertEqual(repo.connected.first?.1, other)
        XCTAssertEqual(model.notice, "Conectados!")
        XCTAssertEqual(model.stats.friends, 3)

        repo.connectResult = .failure(Boom())
        await model.connect(scanned: other)
        XCTAssertEqual(model.notice, "Falha ao processar conexão.")
        XCTAssertEqual(model.stats.friends, 3)
    }

    func testRespondingToRequestsUpdatesState() async {
        let repo = MockProfileRepository()
        let model = ProfileViewModel(repository: repo)
        await model.load(userID: me)
        let request = model.requests[0]
        await model.respond(to: request, accept: true)
        XCTAssertTrue(model.requests.isEmpty)
        XCTAssertEqual(model.stats.friends, 3)
        XCTAssertEqual(repo.responded.first?.1, true)
    }

    func testVerificationRequestOnlyOnce() async {
        let repo = MockProfileRepository()
        let model = ProfileViewModel(repository: repo)
        await model.load(userID: me)
        XCTAssertTrue(model.canRequestVerification)
        await model.requestVerification()
        XCTAssertTrue(model.verificationRequested)
        XCTAssertFalse(model.canRequestVerification)
        await model.requestVerification()
        XCTAssertEqual(repo.verificationRequests, 1)
        XCTAssertEqual(model.notice, "Já está em análise!")
    }

    func testSaveValidatesAndUpdatesProfile() async {
        let repo = MockProfileRepository()
        let model = ProfileViewModel(repository: repo)
        await model.load(userID: me)
        var edits = model.edits()
        edits.fullName = " "
        let rejected = await model.save(edits)
        XCTAssertFalse(rejected)
        XCTAssertEqual(model.notice, "Nickname inválido!")
        edits.fullName = " Ana Maria "
        edits.bio = "Surfista"
        let saved = await model.save(edits)
        XCTAssertTrue(saved)
        XCTAssertEqual(model.displayName, "Ana Maria")
        XCTAssertEqual(model.profile?.bio, "Surfista")
    }

    func testAvatarUpload() async {
        let model = ProfileViewModel(repository: MockProfileRepository())
        await model.load(userID: me)
        await model.setAvatar(jpeg: Data([1, 2, 3]))
        XCTAssertEqual(model.profile?.avatarURL, "https://x/avatar.jpg")
    }
}

@MainActor
final class SessionAccountNameTests: XCTestCase {
    func testAccountNameIsEmailLocalPart() {
        let store = SessionStore.preview(signedIn: true)
        XCTAssertEqual(store.accountName, "visitante")
        XCTAssertNil(SessionStore.preview(signedIn: false).accountName)
    }
}
