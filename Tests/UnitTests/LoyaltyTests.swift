import CoreLocation
import XCTest
@testable import Itacare

private final class FakeLoyalty: LoyaltyRepository, @unchecked Sendable {
    var list = [LoyaltyCard(merchantID: "m1", merchantName: "Bar", stamps: 3, goal: 10, reward: "Suco")]
    var read: [String] = []
    var joined: [(String, String, Bool)] = []
    func cards() async throws -> [LoyaltyCard] { list }
    func notices() async throws -> [LoyaltyNotice] {
        [LoyaltyNotice(id: "1", merchantName: "Bar", title: "Oi", message: "m"), LoyaltyNotice(id: "2", merchantName: "Bar", title: "Lido", message: "m", isRead: true)]
    }
    func markRead(ids: [String]) async throws { read = ids }
    func promotions(merchantID: String) async throws -> [LoyaltyPromotion] { [] }
    func customerCode() async throws -> LoyaltyCustomerCode { LoyaltyCustomerCode(code: "ABC", expiresAt: Date()) }
    func join(merchantID: String, token: String, position: (lat: Double, lng: Double, accuracy: Double)?) async throws -> LoyaltyVisit {
        joined.append((merchantID, token, position != nil))
        return LoyaltyVisit(isOK: true, reason: position == nil ? "sem_gps" : nil)
    }
    func leave(merchantID: String) async throws {}
}

@MainActor
final class LoyaltyTests: XCTestCase {
    private let qr = "https://app.maisitacare.io/fiel/m1?t=abcdef0123456789"

    func testDecodesServerAnswers() throws {
        let card = try JSONDecoder().decode(LoyaltyCard.self, from: Data(#"{"merchant_id":"m","comercio":"Bar","selos":4,"meta":5,"brinde":"Suco","visitas":14,"resgates":2,"completo":false,"ativo":true,"nivel":"prata","proximo_nivel":"ouro","faltam_visitas":1}"#.utf8))
        XCTAssertEqual(card.level, .prata)
        XCTAssertEqual(card.nextLevel, .ouro)
        let visit = try JSONDecoder().decode(LoyaltyVisit.self, from: Data(#"{"ok":true,"registrada":true,"xp":10,"subiu_nivel":true,"merchant_id":"m","comercio":"Bar","selos":5,"meta":5,"brinde":"Suco","visitas":5,"resgates":0,"completo":true,"nivel":"prata"}"#.utf8))
        XCTAssertTrue(visit.message.contains("Cartão cheio em Bar"))
        XCTAssertTrue(visit.message.contains("Prata"))
        XCTAssertTrue(visit.message.contains("+10 XP"))
        let paused = try JSONDecoder().decode(LoyaltyVisit.self, from: Data(#"{"ok":false,"motivo":"programa_inativo"}"#.utf8))
        XCTAssertNil(paused.card)
        XCTAssertEqual(paused.message, LoyaltyVisit.reasons["programa_inativo"])
        XCTAssertEqual(LoyaltyCustomerCode(code: "A1", expiresAt: Date()).qrText, "ITAFIEL:A1")
    }

    func testJoinRequiresLoyaltyQRAndWorksWithoutGPS() async {
        let repo = FakeLoyalty()
        let model = LoyaltyViewModel(repository: repo)
        await model.join(qr: "https://app.maisitacare.io/checkin/m1?t=abcdef0123456789", location: nil)
        XCTAssertNotNil(model.notice)
        XCTAssertTrue(repo.joined.isEmpty)
        await model.join(qr: qr, location: nil)
        XCTAssertEqual(repo.joined.first?.0, "m1")
        XCTAssertEqual(repo.joined.first?.2, false)
        XCTAssertEqual(model.visit?.message, LoyaltyVisit.reasons["sem_gps"])
        await model.join(qr: qr, location: CLLocation(latitude: -14.27, longitude: -38.99))
        XCTAssertEqual(repo.joined.last?.2, true)
    }

    func testNoticesLeaveAndReset() async {
        let repo = FakeLoyalty()
        let model = LoyaltyViewModel(repository: repo)
        await model.load()
        XCTAssertEqual(model.unread, 1)
        await model.markNoticesRead()
        XCTAssertEqual(repo.read, ["1"])
        XCTAssertEqual(model.unread, 0)
        await model.leave(model.cards[0])
        XCTAssertTrue(model.cards.isEmpty)
        await model.renewCode()
        model.reset()
        XCTAssertNil(model.code)
        XCTAssertTrue(model.notices.isEmpty)
    }

    func testPasswordRules() {
        XCTAssertNotNil(PasswordRules.error(current: "", new: "123456", repeated: "123456", needsCurrent: true))
        XCTAssertNil(PasswordRules.error(current: "", new: "123456", repeated: "123456", needsCurrent: false))
        XCTAssertNotNil(PasswordRules.error(current: "a", new: "12345", repeated: "12345", needsCurrent: true))
        XCTAssertNotNil(PasswordRules.error(current: "a", new: "123456", repeated: "1234567", needsCurrent: true))
    }

    func testReportCodesMatchServerCheck() {
        XCTAssertEqual(Set(ReportReason.allCases.map(\.code)), ["spam", "ofensivo", "assedio", "sexual", "golpe", "falso", "perigo", "outro"])
    }
}
