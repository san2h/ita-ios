import XCTest
@testable import Itacare

/// Serviço falso: registra chamadas e pode falhar sob demanda.
final class MockAuthService: AuthServicing {
    var calls: [String] = []
    var errorToThrow: Error?
    var signUpOutcome: SignUpOutcome = .needsEmailCode

    private func record(_ call: String) throws {
        calls.append(call)
        if let errorToThrow { throw errorToThrow }
    }

    func signIn(email: String, password: String) async throws { try record("signIn:\(email)") }
    func sendPhoneCode(to phone: String) async throws { try record("sendPhoneCode:\(phone)") }
    func verifyPhoneCode(phone: String, code: String) async throws { try record("verifyPhoneCode:\(code)") }
    func signUp(email: String, password: String) async throws -> SignUpOutcome {
        try record("signUp:\(email)")
        return signUpOutcome
    }
    func verifySignUpCode(email: String, code: String) async throws { try record("verifySignUpCode:\(code)") }
    func resendSignUpCode(email: String) async throws { try record("resend") }
    func sendPasswordReset(email: String) async throws { try record("reset") }
    func signInWithApple(idToken: String, rawNonce: String) async throws { try record("apple") }
    func signInWithGoogle() async throws { try record("google") }
    func completeOnboarding() async throws { try record("onboarding") }
    func signOut() async throws { try record("signOut") }
    var usesAppleSignIn: Bool { false }
    func deleteAccount(appleAuthorizationCode: String?) async throws { try record("deleteAccount") }
    var hasPassword: Bool { true }
    func changePassword(current: String?, new: String) async throws { try record("changePassword") }
}

@MainActor
final class LoginViewModelTests: XCTestCase {
    struct Boom: Error {}

    func testEmailLoginCallsServiceAndClearsLoading() async {
        let auth = MockAuthService()
        let model = LoginViewModel(auth: auth)
        model.email = "a@b.com"
        model.password = "123456"

        await model.signInWithEmail()

        XCTAssertEqual(auth.calls, ["signIn:a@b.com"])
        XCTAssertFalse(model.isLoading)
        XCTAssertNil(model.errorMessage)
    }

    func testEmptyEmailLoginAsksToFillInsteadOfCallingService() async {
        let auth = MockAuthService()
        let model = LoginViewModel(auth: auth)

        await model.signInWithEmail()

        XCTAssertTrue(auth.calls.isEmpty)
        XCTAssertEqual(model.errorMessage, "Preencha o e-mail e a senha.")
    }

    func testEmailLoginFailureShowsWebMessage() async {
        let auth = MockAuthService()
        auth.errorToThrow = Boom()
        let model = LoginViewModel(auth: auth)
        model.email = "a@b.com"
        model.password = "errada"

        await model.signInWithEmail()

        XCTAssertEqual(model.errorMessage, "E-mail ou senha incorretos. Verifique suas credenciais.")
    }

    func testSendingPhoneCodeMovesToCodeStep() async {
        let auth = MockAuthService()
        let model = LoginViewModel(auth: auth)
        model.phone = "73999999999"

        await model.sendPhoneCode()

        XCTAssertEqual(model.step, .phoneCode)
        XCTAssertEqual(auth.calls, ["sendPhoneCode:73999999999"])
    }

    func testPhoneCodeFailureStaysOnForm() async {
        let auth = MockAuthService()
        auth.errorToThrow = Boom()
        let model = LoginViewModel(auth: auth)
        model.phone = "73999999999"

        await model.sendPhoneCode()

        XCTAssertEqual(model.step, .form)
        XCTAssertEqual(model.errorMessage, "Erro ao enviar o código para este celular.")
    }

    func testCancelledGoogleLoginShowsNoError() async {
        let auth = MockAuthService()
        auth.errorToThrow = CancellationError()
        let model = LoginViewModel(auth: auth)

        await model.signInWithGoogle()

        XCTAssertNil(model.errorMessage)
    }

    func testSubmitRules() {
        let model = LoginViewModel(auth: MockAuthService())
        XCTAssertFalse(model.canSubmitEmail)
        model.email = "a@b.com"; model.password = "x"
        XCTAssertTrue(model.canSubmitEmail)
        model.phone = "7399"
        XCTAssertFalse(model.canSubmitPhone)
        model.phone = "73999999999"
        XCTAssertTrue(model.canSubmitPhone)
        model.code = "12345"
        XCTAssertFalse(model.canSubmitCode)
        model.code = "123456"
        XCTAssertTrue(model.canSubmitCode)
    }
}

@MainActor
final class RegisterViewModelTests: XCTestCase {
    func testMismatchedPasswordsDoNotCallService() async {
        let auth = MockAuthService()
        let model = RegisterViewModel(auth: auth)
        model.email = "a@b.com"
        model.password = "123456"
        model.confirmPassword = "654321"
        model.acceptedTerms = true

        await model.signUp()

        XCTAssertTrue(auth.calls.isEmpty)
        XCTAssertEqual(model.errorMessage, "As senhas não coincidem.")
    }

    func testSignUpNeedsAcceptedTerms() async {
        let auth = MockAuthService()
        let model = RegisterViewModel(auth: auth)
        model.email = "a@b.com"
        model.password = "123456"
        model.confirmPassword = "123456"
        XCTAssertFalse(model.canSubmit)

        await model.signUp()

        XCTAssertTrue(auth.calls.isEmpty)
        XCTAssertNotNil(model.errorMessage)
        model.acceptedTerms = true
        XCTAssertTrue(model.canSubmit)
    }

    func testSignUpRequiringCodeMovesToCodeStep() async {
        let auth = MockAuthService()
        let model = RegisterViewModel(auth: auth)
        model.email = "a@b.com"
        model.password = "123456"
        model.confirmPassword = "123456"
        model.acceptedTerms = true

        await model.signUp()

        XCTAssertEqual(model.step, .emailCode)
        XCTAssertEqual(model.successMessage, "Enviamos um código de verificação para o seu e-mail!")
    }
}
