import CoreLocation
import XCTest
@testable import Itacare

private final class FakeCheckIn: CheckInRepository, @unchecked Sendable {
    var merchantResult: Merchant?
    var already = false
    var created: [String] = []
    var failCreate = false

    func merchant(id: String) async throws -> Merchant? { merchantResult }
    func hasCheckedIn(userID: String, merchantID: String, since: Date) async throws -> Bool { already }
    func create(userID: String, merchantID: String) async throws -> String {
        if failCreate { throw URLError(.badServerResponse) }
        created.append(merchantID)
        return "ck1"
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
    func testQRParsing() {
        XCTAssertEqual(CheckInRules.merchantID(fromQR: "https://itacare.app/checkin/ABC-123"), "abc-123")
        XCTAssertEqual(CheckInRules.merchantID(fromQR: "itacare.app/checkin/abc"), "abc")
        XCTAssertEqual(CheckInRules.merchantID(fromQR: "  abc-123  "), "abc-123")
        XCTAssertNil(CheckInRules.merchantID(fromQR: "https://evil.com/checkin/abc"))
        XCTAssertNil(CheckInRules.merchantID(fromQR: "https://itacare.app/invite/abc"))
        XCTAssertNil(CheckInRules.merchantID(fromQR: "https://itacare.app/checkin/abc/extra"))
        XCTAssertNil(CheckInRules.merchantID(fromQR: "javascript:alert(1)"))
        XCTAssertNil(CheckInRules.merchantID(fromQR: ""))
        XCTAssertNil(CheckInRules.merchantID(fromQR: "a b"))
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
    private let near = location(lat: -14.2785, lng: -38.9957)

    func testSuccessCreatesCheckInAndAwardsXPWithCheckInID() async {
        let repo = FakeCheckIn(); repo.merchantResult = merchant()
        let xp = XPSpy()
        let model = CheckInViewModel(repository: repo, xp: xp)
        await model.process(qr: "https://itacare.app/checkin/m1", userID: "u", location: near)
        XCTAssertEqual(model.outcome, .success(merchant: merchant(), xp: 50))
        XCTAssertEqual(xp.calls.first?.0, "CHECK_IN_FISICO")
        XCTAssertEqual(xp.calls.first?.1, "ck1")
    }

    func testAlreadyTodayDoesNotCreateNorAward() async {
        let repo = FakeCheckIn(); repo.merchantResult = merchant(); repo.already = true
        let xp = XPSpy()
        let model = CheckInViewModel(repository: repo, xp: xp)
        await model.process(qr: "m1", userID: "u", location: near)
        XCTAssertEqual(model.outcome, .alreadyToday(merchant: merchant()))
        XCTAssertTrue(repo.created.isEmpty)
        XCTAssertTrue(xp.calls.isEmpty)
    }

    func testTooFarAndNoLocationAndInvalidQR() async {
        let repo = FakeCheckIn(); repo.merchantResult = merchant()
        let model = CheckInViewModel(repository: repo, xp: XPSpy())
        await model.process(qr: "m1", userID: "u", location: location(lat: -14.30, lng: -38.99))
        if case .tooFar = model.outcome {} else { XCTFail("esperava tooFar") }
        await model.process(qr: "m1", userID: "u", location: nil)
        XCTAssertEqual(model.outcome, .noLocation(weak: false))
        await model.process(qr: "https://x.com/y", userID: "u", location: near)
        XCTAssertEqual(model.outcome, .invalidQR)
        XCTAssertTrue(repo.created.isEmpty)
    }

    func testUnknownMerchantAndFailure() async {
        let repo = FakeCheckIn()
        let model = CheckInViewModel(repository: repo, xp: XPSpy())
        await model.process(qr: "m1", userID: "u", location: near)
        XCTAssertEqual(model.outcome, .notFound)
        repo.merchantResult = merchant(); repo.failCreate = true
        await model.process(qr: "m1", userID: "u", location: near)
        XCTAssertEqual(model.outcome, .failed)
    }
}
