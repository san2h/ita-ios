import Foundation
import Observation

@MainActor
@Observable
final class RegisterViewModel {
    enum Step: Equatable {
        case form
        case emailCode
    }

    var step: Step = .form
    var email = ""
    var password = ""
    var confirmPassword = ""
    var code = ""
    /// Aceite dos Termos e da Política (obrigatório, como no Android; vai para os metadados da conta).
    var acceptedTerms = false
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    private(set) var successMessage: String?

    private let auth: AuthServicing

    init(auth: AuthServicing) {
        self.auth = auth
    }

    var canSubmit: Bool { !email.isEmpty && !password.isEmpty && !confirmPassword.isEmpty && acceptedTerms && !isLoading }
    var canVerify: Bool { code.count == 6 && !isLoading }

    func signUp() async {
        errorMessage = nil
        successMessage = nil
        guard password == confirmPassword else {
            errorMessage = "As senhas não coincidem."
            return
        }
        guard acceptedTerms else {
            errorMessage = "Aceite os Termos de Uso e a Política de Privacidade para criar a conta."
            return
        }
        isLoading = true
        defer { isLoading = false }
        do {
            let outcome = try await auth.signUp(email: email, password: password)
            if outcome == .needsEmailCode {
                step = .emailCode
                successMessage = "Enviamos um código de verificação para o seu e-mail!"
            }
            // `.signedIn`: o SessionStore assume e o onboarding aparece.
        } catch {
            errorMessage = AuthErrorMessage.text(for: error, context: .signUp)
        }
    }

    func verifyCode() async {
        errorMessage = nil
        isLoading = true
        defer { isLoading = false }
        do {
            try await auth.verifySignUpCode(email: email, code: code)
        } catch {
            errorMessage = AuthErrorMessage.text(for: error, context: .verifyCode)
        }
    }

    func resendCode() async {
        errorMessage = nil
        successMessage = nil
        do {
            try await auth.resendSignUpCode(email: email)
            successMessage = "Novo código enviado! Verifique seu e-mail."
        } catch {
            errorMessage = AuthErrorMessage.text(for: error, context: .resendCode)
        }
    }
}
