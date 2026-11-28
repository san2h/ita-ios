import XCTest
@testable import Itacare

final class MerchantCategoryTests: XCTestCase {
    func testPartnerAlwaysGetsLargePin() {
        XCTAssertTrue(MerchantCategory.usesLargePin(category: "restaurantes", isPartner: true))
        XCTAssertTrue(MerchantCategory.usesLargePin(category: nil, isPartner: true))
    }

    func testPublicCategoriesGetLargePin() {
        for category in ["Praias", "Cultura", "Polícia", "Postos"] {
            XCTAssertTrue(MerchantCategory.usesLargePin(category: category, isPartner: false), category)
        }
    }

    func testRegularMerchantGetsSmallDot() {
        XCTAssertFalse(MerchantCategory.usesLargePin(category: "Restaurantes", isPartner: false))
        XCTAssertFalse(MerchantCategory.usesLargePin(category: "", isPartner: false))
    }

    func testStyleNormalizesCaseAndWhitespace() {
        XCTAssertEqual(MerchantCategory.style(for: "  Pizzarias "), MerchantCategory.style(for: "pizzarias"))
        XCTAssertEqual(MerchantCategory.style(for: "Café").emoji, "☕")
        XCTAssertEqual(MerchantCategory.style(for: "Cafés").emoji, "☕")
    }

    func testUnknownCategoryFallsBackToPin() {
        XCTAssertEqual(MerchantCategory.style(for: "oficinas").emoji, "📍")
        XCTAssertEqual(MerchantCategory.style(for: nil).emoji, "📍")
    }
}
