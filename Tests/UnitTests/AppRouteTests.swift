import XCTest
@testable import Itacare

final class AppRouteTests: XCTestCase {
    func testAcceptsWhitelistedNativeRoutes() {
        XCTAssertEqual(AppRoute(llmPath: "/explore"), .map(category: nil))
        XCTAssertEqual(AppRoute(llmPath: "/premium"), .premium(tab: nil))
        XCTAssertEqual(AppRoute(llmPath: "/profile"), .profile)
    }

    func testWhitelistedButNotNativeYet() {
        guard case let .notYetAvailable(path, description)? = AppRoute(llmPath: "/rides") else {
            return XCTFail("Esperava .notYetAvailable para /rides")
        }
        XCTAssertEqual(path, "/rides")
        XCTAssertEqual(description, "Ver caronas disponíveis")
    }

    func testRejectsUnknownRoutes() {
        XCTAssertNil(AppRoute(llmPath: "/admin"))
        XCTAssertNil(AppRoute(llmPath: "/lojista"))
        XCTAssertNil(AppRoute(llmPath: "https://example.com"))
        XCTAssertNil(AppRoute(llmPath: ""))
    }

    func testTrimsAndIgnoresCase() {
        XCTAssertEqual(AppRoute(llmPath: "  /Explore \n"), .map(category: nil))
    }

    func testWhitelistMirrorsWebCount() {
        // ROTAS_PERMITIDAS no app web tem 14 rotas. Se mudar lá, mude aqui.
        XCTAssertEqual(AppRoute.llmAllowedPaths.count, 14)
    }
}
