import CoreLocation
import Supabase
import XCTest
@testable import Itacare

private final class FakeCheckIn: CheckInRepository, @unchecked Sendable {
    var merchantResult: Merchant?
    var already = false
    var created: [String] = []
    var error: Error?

    func merchant(id: String) async throws -> Merchant? { merchantResult }
    func register(merchantID: String, token: String, latitude: Double, longitude: Double, accuracy: Double) async throws -> CheckInReceipt {
        if let error { throw error }
        created.append("\(merchantID)|\(token)")
        return CheckInReceipt(id: "ck1", alreadyToday: already)
    }
}

private final class XPSpy: XPAwarding, @unchecked Sendable {
    var calls: [(String, String?)] = []
    func award(action: String, reference: String?) async -> XPAward {
        calls.append((action, reference))
        return XPAward(awarded: true, amount: 50)
    }
}

private func merchant(lat: Double? = -14.2784, lng: Double? = -38.9957) -> Merchant {
    Merchant(id: "m1", name: "Pizzaria", category: "restaurante", address: nil, latitude: lat, longitude: lng, isPartner: false)
}

private func location(lat: Double, lng: Double, accuracy: Double = 10) -> CLLocation {
    CLLocation(coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lng), altitude: 0,
               horizontalAccuracy: accuracy, verticalAccuracy: 0, timestamp: Date())
}

final class CheckInRulesTests: XCTestCase {
    private let token = "abcdef0123456789abcdef"

    func testQRParsing() {
        XCTAssertEqual(ScannedQR("https://app.maisitacare.io/checkin/ABC-123?t=\(token)"), .checkIn(merchantID: "abc-123", token: token))
        XCTAssertEqual(ScannedQR(" itacare.app/checkin/abc?t=\(token) "), .checkIn(merchantID: "abc", token: token))
        XCTAssertEqual(ScannedQR("https://app.maisitacare.io/fiel/abc?t=\(token)"), .loyalty(merchantID: "abc", token: token))
        // QR antigo, ou código malformado: sem token.
        XCTAssertEqual(ScannedQR("https://itacare.app/checkin/abc"), .checkIn(merchantID: "abc", token: nil))
        XCTAssertEqual(ScannedQR("https://itacare.app/checkin/abc?t=a%20b"), .checkIn(merchantID: "abc", token: nil))
        for bad in ["https://evil.com/checkin/abc?t=\(token)", "https://app.maisitacare.io.evil.com/checkin/abc", "https://itacare.app/invite/abc",
                    "https://itacare.app/checkin/abc/extra", "javascript:alert(1)", "abc-123", "", "a b"] {
            XCTAssertNil(ScannedQR(bad), bad)
        }
    }

    func testReceiptDecoding() throws {
        let ok = try JSONDecoder().decode(CheckInReceipt.self, from: Data(#"{"status":"ok","checkin_id":"c1","distancia_m":12}"#.utf8))
        XCTAssertEqual(ok, CheckInReceipt(id: "c1"))
        let repeated = try JSONDecoder().decode(CheckInReceipt.self, from: Data(#"{"status":"ja_feito","checkin_id":"c1"}"#.utf8))
        XCTAssertTrue(repeated.alreadyToday)
    }

    func testProximity() {
        let place = CLLocationCoordinate2D(latitude: -14.2784, longitude: -38.9957)
        XCTAssertEqual(CheckInRules.proximity(user: nil, merchant: place), .noLocation)
        XCTAssertEqual(CheckInRules.proximity(user: location(lat: -14.2784, lng: -38.9957), merchant: nil), .noMerchantPoint)
        XCTAssertEqual(CheckInRules.proximity(user: location(lat: -14.2784, lng: -38.9957, accuracy: 900), merchant: place), .weakSignal)
        XCTAssertEqual(CheckInRules.proximity(user: location(lat: -14.2786, lng: -38.9958), merchant: place), .ok)
        if case .tooFar(let meters) = CheckInRules.proximity(user: location(lat: -14.2900, lng: -38.9957), merchant: place) {
            XCTAssertGreaterThan(meters, 300)
        } else { XCTFail("deveria estar longe") }
    }
}

@MainActor
final class CheckInViewModelTests: XCTestCase {
    private let qr = "https://app.maisitacare.io/checkin/m1?t=abcdef0123456789"
    private let near = location(lat: -14.2785, lng: -38.9957)

    func testSuccessCreatesCheckInAndAwardsXPWithCheckInID() async {
        let repo = FakeCheckIn(); repo.merchantResult = merchant()
        let xp = XPSpy()
        let model = CheckInViewModel(repository: repo, xp: xp)
        await model.process(qr: qr, location: near)
        XCTAssertEqual(model.outcome, .success(merchant: merchant(), xp: 50))
        XCTAssertEqual(xp.calls.first?.0, "CHECK_IN_FISICO")
        XCTAssertEqual(xp.calls.first?.1, "ck1")
        XCTAssertEqual(repo.created, ["m1|abcdef0123456789"])
    }

    func testAlreadyTodayDoesNotAward() async {
        let repo = FakeCheckIn(); repo.merchantResult = merchant(); repo.already = true
        let xp = XPSpy()
        let model = CheckInViewModel(repository: repo, xp: xp)
        await model.process(qr: qr, location: near)
        XCTAssertEqual(model.outcome, .alreadyToday(merchant: merchant()))
        XCTAssertTrue(xp.calls.isEmpty)
    }

    func testTooFarAndNoLocationAndInvalidQR() async {
        let repo = FakeCheckIn(); repo.merchantResult = merchant()
        let model = CheckInViewModel(repository: repo, xp: XPSpy())
        await model.process(qr: qr, location: location(lat: -14.30, lng: -38.99))
        if case .tooFar = model.outcome {} else { XCTFail("esperava tooFar") }
        await model.process(qr: qr, location: nil)
        XCTAssertEqual(model.outcome, .noLocation(weak: false))
        await model.process(qr: "https://x.com/y", location: near)
        XCTAssertEqual(model.outcome, .invalidQR)
        XCTAssertTrue(repo.created.isEmpty)
    }

    func testUnknownMerchantAndFailure() async {
        let repo = FakeCheckIn()
        let model = CheckInViewModel(repository: repo, xp: XPSpy())
        await model.process(qr: qr, location: near)
        XCTAssertEqual(model.outcome, .notFound)
        repo.merchantResult = merchant(); repo.error = URLError(.badServerResponse)
        await model.process(qr: qr, location: near)
        XCTAssertEqual(model.outcome, .failed)
    }

    func testServerReasonOldAndLoyaltyQR() async {
        let repo = FakeCheckIn(); repo.merchantResult = merchant()
        let model = CheckInViewModel(repository: repo, xp: XPSpy())
        await model.process(qr: "https://itacare.app/checkin/m1", location: near)
        XCTAssertEqual(model.outcome, .outdatedQR)
        await model.process(qr: "https://app.maisitacare.io/fiel/m1?t=abcdef0123456789", location: near)
        XCTAssertEqual(model.outcome, .loyaltyQR)
        XCTAssertTrue(repo.created.isEmpty)
        repo.error = PostgrestError(code: "P0001", message: "QR Code inválido ou desatualizado.")
        await model.process(qr: qr, location: near)
        XCTAssertEqual(model.outcome, .rejected("QR Code inválido ou desatualizado."))
        // Erro técnico do banco não aparece para o usuário.
        repo.error = PostgrestError(code: "42P01", message: "relation does not exist")
        await model.process(qr: qr, location: near)
        XCTAssertEqual(model.outcome, .failed)
    }
}
