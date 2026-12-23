import XCTest
@testable import Itacare

private final class FakeContent: AdminContentRepository, @unchecked Sendable {
    var claimList = [AdminClaim(id: "c1", merchantName: "A"), AdminClaim(id: "c2", merchantName: "B")]
    var decided: [(String, Bool)] = []
    var savedPlaces: [(PlaceDraft, String?)] = []
    var failSave = false

    func places() async throws -> [AdminPlace] { [AdminPlace(id: "m1", name: "Local")] }
    func savePlace(_ draft: PlaceDraft, editingID: String?) async throws {
        if failSave { throw URLError(.badServerResponse) }
        savedPlaces.append((draft, editingID))
    }
    func qrToken(_ kind: AdminQR.Kind, merchantID: String, renew: Bool) async throws -> String { "t" }
    func claims() async throws -> [AdminClaim] { claimList }
    func decideClaim(id: String, approve: Bool) async throws { decided.append((id, approve)) }
    func promotions() async throws -> [AdminPromotion] { [] }
    var created: [PromotionNoticeDraft] = []
    func createPromotion(_ draft: PromotionNoticeDraft) async throws { created.append(draft) }
    func updatePromotion(_ promotion: AdminPromotion) async throws {}
    func deletePromotion(id: String) async throws {}
    func clubs() async throws -> [Club] { [] }
    func saveClub(_ draft: ClubDraft, editingID: String?) async throws {}
    func deleteClub(id: String) async throws {}
}

@MainActor
final class AdminContentTests: XCTestCase {
    func testQRFormatsMatchScanners() {
        let code = "abcdef0123456789"
        XCTAssertEqual(ScannedQR(AdminQR.url(.checkIn, merchantID: "abc", token: code)), .checkIn(merchantID: "abc", token: code))
        XCTAssertEqual(EventCheckInRules.eventID(fromQR: AdminQR.eventCode(eventID: "e1")), "e1")
        XCTAssertEqual(ScannedQR(AdminQR.url(.loyalty, merchantID: "abc", token: code)), .loyalty(merchantID: "abc", token: code))
    }

    func testPlaceValidation() {
        var d = PlaceDraft()
        XCTAssertNotNil(d.validationError)
        d.name = "Bar do Zé"; d.category = "bares"
        XCTAssertNil(d.validationError)
        d.latitudeText = "-14,27"
        XCTAssertNotNil(d.validationError, "latitude sem longitude")
        d.longitudeText = "-38.99"
        XCTAssertNil(d.validationError)
        XCTAssertEqual(d.latitude, -14.27)
        d.latitudeText = "95"
        XCTAssertNotNil(d.validationError)
        d.latitudeText = ""; d.longitudeText = ""; d.menuURL = "javascript:alert(1)"
        XCTAssertNotNil(d.validationError)
    }

    func testClubValidation() {
        var d = ClubDraft()
        d.name = "Clube"
        XCTAssertNil(d.validationError)
        d.isPaid = true
        XCTAssertNotNil(d.validationError)
        d.priceText = "29,90"
        XCTAssertNil(d.validationError)
        XCTAssertEqual(d.price, 29.9)
        d.limitText = "0"
        XCTAssertNotNil(d.validationError)
    }

    func testPromotionNeedsTitle() {
        XCTAssertNotNil(AdminPromotion(id: "1", title: " ").validationError)
        XCTAssertNil(AdminPromotion(id: "1", title: "Promo boa").validationError)
    }

    func testCreatePromotionNotice() async {
        let repo = FakeContent()
        let model = AdminContentViewModel(repository: repo)
        var d = PromotionNoticeDraft()
        let rejected = await model.createPromotion(d)
        XCTAssertFalse(rejected)
        XCTAssertTrue(repo.created.isEmpty)
        d.merchantID = "m1"; d.title = "Samba hoje às 19h"
        let ok = await model.createPromotion(d)
        XCTAssertTrue(ok)
        XCTAssertEqual(repo.created.count, 1)
    }

    func testDecideClaimRemovesFromList() async {
        let repo = FakeContent()
        let model = AdminContentViewModel(repository: repo)
        await model.loadClaims()
        XCTAssertEqual(model.claims.count, 2)
        await model.decideClaim(model.claims[0], approve: true)
        XCTAssertEqual(model.claims.map(\.id), ["c2"])
        XCTAssertEqual(repo.decided.first?.0, "c1")
        XCTAssertEqual(repo.decided.first?.1, true)
    }

    func testSavePlaceInvalidDoesNotCallServer() async {
        let repo = FakeContent()
        let model = AdminContentViewModel(repository: repo)
        let ok = await model.savePlace(PlaceDraft(), editingID: nil)
        XCTAssertFalse(ok)
        XCTAssertTrue(repo.savedPlaces.isEmpty)
        XCTAssertNotNil(model.notice)
    }

    func testSavePlaceFailureKeepsSheetOpen() async {
        let repo = FakeContent(); repo.failSave = true
        let model = AdminContentViewModel(repository: repo)
        var d = PlaceDraft(); d.name = "Bar"; d.category = "bares"
        let ok = await model.savePlace(d, editingID: nil)
        XCTAssertFalse(ok)
        XCTAssertNotNil(model.notice)
    }
}
