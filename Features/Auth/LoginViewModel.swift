import AuthenticationServices
import Foundation
import Observation

@MainActor
@Observable
final class LoginViewModel {
    enum Method: String, CaseIterable, Identifiable {
        case email = "E-mail"
        case phone = "Celular / WhatsApp"
        var id: String { rawValue }
    }

    enum Step: Equatable {
        case form
        case phoneCode
    }

    /// Igual a `LOGIN_CELULAR_ATIVO` do Android: o envio de SMS ainda não está contratado. Virar `true` quando estiver.
    static let isPhoneLoginEnabled = false

    private(set) var method: Method = .email
    var step: Step = .form
    var email = ""
    var password = ""
    var phone = ""
    var code = ""
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    private let auth: AuthServicing
    private var currentAppleNonce = ""

    init(auth: AuthServicing) {
        self.auth = auth
    }

    var canSubmitEmail: Bool { !email.isEmpty && !password.isEmpty && !isLoading }
    var canSubmitPhone: Bool { phone.filter(\.isNumber).count >= 10 && !isLoading }
    var canSubmitCode: Bool { code.count == 6 && !isLoading }

    func select(_ method: Method) {
        self.method = method
        errorMessage = nil
    }

    // MARK: E-mail e senha

    func signInWithEmail() async {
        guard canSubmitEmail else {
            if !isLoading { errorMessage = "Preencha o e-mail e a senha." }
            return
        }
        await run(.emailLogin) { [auth, email, password] in
            try await auth.signIn(email: email, password: password)
        }
    }

    // MARK: Celular (SMS)

    func sendPhoneCode() async {
        let succeeded = await run(.sendPhoneCode) { [auth, phone] in
            try await auth.sendPhoneCode(to: phone)
        }
        if succeeded {
            code = ""
            step = .phoneCode
        }
    }

    func verifyPhoneCode() async {
        await run(.verifyCode) { [auth, phone, code] in
            try await auth.verifyPhoneCode(phone: phone, code: code)
        }
    }

    func backToForm() {
        step = .form
        errorMessage = nil
    }

    // MARK: Apple

    /// Configura o pedido: o hash do nonce vai para a Apple; o valor bruto fica guardado para o Supabase.
    func prepareAppleRequest(_ request: ASAuthorizationAppleIDRequest) {
        currentAppleNonce = AppleNonce.random()
        request.requestedScopes = [.fullName, .email]
        request.nonce = AppleNonce.sha256(currentAppleNonce)
    }

    func handleAppleResult(_ result: Result<ASAuthorization, Error>) async {
        switch result {
        case let .success(authorization):
            guard
                let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                let tokenData = credential.identityToken,
                let idToken = String(data: tokenData, encoding: .utf8)
            else {
                errorMessage = AuthErrorMessage.fallback(for: .social)
                return
            }
            let nonce = currentAppleNonce
            await run(.social) { [auth] in
                try await auth.signInWithApple(idToken: idToken, rawNonce: nonce)
            }
        case let .failure(error):
            if !AuthErrorMessage.isUserCancellation(error) {
                errorMessage = AuthErrorMessage.text(for: error, context: .social)
            }
        }
    }

    // MARK: Google

    func signInWithGoogle() async {
        await run(.social) { [auth] in
            try await auth.signInWithGoogle()
        }
    }

    // MARK: Execução comum

    /// Roda uma operação mostrando carregamento e traduzindo erros. Retorna `true` em caso de sucesso.
    @discardableResult
    private func run(_ context: AuthErrorMessage.Context, _ operation: @escaping () async throws -> Void) async -> Bool {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            try await operation()
            return true
        } catch {
            if !AuthErrorMessage.isUserCancellation(error) {
                errorMessage = AuthErrorMessage.text(for: error, context: context)
            }
            return false
        }
    }
}
