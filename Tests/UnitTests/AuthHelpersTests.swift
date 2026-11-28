import XCTest
@testable import Itacare

final class AuthHelpersTests: XCTestCase {
    // MARK: PhoneNumber (mesma regra do Login.jsx)

    func testBrazilianNumberGetsCountryCode() {
        XCTAssertEqual(PhoneNumber.e164("73999999999"), "+5573999999999")
        XCTAssertEqual(PhoneNumber.e164(" (73) 99999-9999 "), "+5573999999999")
    }

    func testInternationalNumberIsKept() {
        XCTAssertEqual(PhoneNumber.e164("+351912345678"), "+351912345678")
    }

    // MARK: AppleNonce

    func testSHA256MatchesKnownVector() {
        XCTAssertEqual(
            AppleNonce.sha256("abc"),
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        )
    }

    func testRandomNonceHasRequestedLengthAndVaries() {
        let a = AppleNonce.random()
        let b = AppleNonce.random()
        XCTAssertEqual(a.count, 32)
        XCTAssertNotEqual(a, b)
    }

    // MARK: Plano e onboarding

    func testPremiumTypesMirrorUsePlan() {
        for type in ["premium", "premium_user", "comerciante_premium", "admin"] {
            XCTAssertTrue(Plan.isPremium(type), type)
        }
        XCTAssertFalse(Plan.isPremium("free"))
        XCTAssertFalse(Plan.isPremium(nil))
    }

    @MainActor
    func testOnboardingRuleMirrorsProtectedRoute() {
        XCTAssertFalse(SessionStore.needsOnboarding(onboardedFlag: true))
        XCTAssertTrue(SessionStore.needsOnboarding(onboardedFlag: false))
        // Contas Google/Apple novas não têm o campo: precisam passar pelo onboarding.
        XCTAssertTrue(SessionStore.needsOnboarding(onboardedFlag: nil))
    }

    // MARK: Mensagens de erro

    func testNetworkErrorMessage() {
        let message = AuthErrorMessage.text(for: URLError(.notConnectedToInternet), context: .emailLogin)
        XCTAssertTrue(message.contains("Sem conexão"))
    }

    func testUnknownErrorFallsBackToContextMessage() {
        struct Boom: Error {}
        XCTAssertEqual(
            AuthErrorMessage.text(for: Boom(), context: .verifyCode),
            "Código inválido ou já expirado. Tente novamente."
        )
    }

    func testCancellationIsSilent() {
        XCTAssertTrue(AuthErrorMessage.isUserCancellation(CancellationError()))
        XCTAssertFalse(AuthErrorMessage.isUserCancellation(URLError(.badURL)))
    }
}
