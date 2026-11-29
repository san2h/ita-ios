import XCTest
@testable import Itacare

final class ErrorDetailTests: XCTestCase {
    func testNetworkErrorIsExplained() {
        XCTAssertTrue(ErrorDetail.text(URLError(.notConnectedToInternet)).hasPrefix("Sem internet"))
    }

    func testGenericErrorUsesItsDescription() {
        struct Boom: LocalizedError { var errorDescription: String? { "permissão negada" } }
        XCTAssertEqual(ErrorDetail.text(Boom()), "permissão negada")
    }
}
