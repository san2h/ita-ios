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

    func testOldSpellingsMatchTheAndroidGroups() {
        for (raw, group) in [("Pousada", "Hospedagem"), ("PousadaHotel", "Hospedagem"), ("restaurante", "Restaurantes"), ("Bar", "Bares"),
                             ("Escola de Surf", "Escola de Surf"), ("Praça", "Praças")] {
            XCTAssertTrue(MerchantCategory.belongs(raw, to: group), raw)
        }
        XCTAssertEqual(MerchantCategory.groups(for: "Cultura, Cafés").map(\.id), ["Cafés", "Cultura"])
        XCTAssertTrue(MerchantCategory.usesLargePin(category: "Cultura, Cafés", isPartner: false))
        // "bar" só vale como palavra inteira.
        XCTAssertFalse(MerchantCategory.belongs("Barbearia", to: "Bares"))
        XCTAssertTrue(MerchantCategory.belongs("Hotel", to: "pousada"))
    }

    func testUnknownCategoryFallsBackToPin() {
        XCTAssertEqual(MerchantCategory.style(for: "xyz").emoji, "📍")
        XCTAssertEqual(MerchantCategory.style(for: nil).emoji, "📍")
    }
}
