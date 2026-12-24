import Foundation
import Supabase

enum SignUpOutcome: Equatable {
    /// Supabase exige confirmação por código enviado ao e-mail.
    case needsEmailCode
    /// Confirmação automática ativa: já entrou.
    case signedIn
}

/// Operações de autenticação. Protocolo para permitir mocks nos testes dos ViewModels.
/// Ao concluir um login, quem atualiza a UI é o `SessionStore` (via `authStateChanges`).
protocol AuthServicing: AnyObject {
    func signIn(email: String, password: String) async throws
    func sendPhoneCode(to phone: String) async throws
    func verifyPhoneCode(phone: String, code: String) async throws
    func signUp(email: String, password: String) async throws -> SignUpOutcome
    func verifySignUpCode(email: String, code: String) async throws
    func resendSignUpCode(email: String) async throws
    func sendPasswordReset(email: String) async throws
    func signInWithApple(idToken: String, rawNonce: String) async throws
    func signInWithGoogle() async throws
    func completeOnboarding() async throws
    func signOut() async throws
    /// A conta entrou com Apple: a exclusão precisa revogar o token da Apple (App Store 5.1.1(v)).
    var usesAppleSignIn: Bool { get }
    /// Exclui a conta e os dados (exigência da App Store 5.1.1(v)). Se vier o código de autorização da Apple, revoga o token
    /// na Apple (função `apple-revoke`, melhor esforço) e depois chama a Edge Function `delete-account`
    /// (a mesma do Android: apaga dados, arquivos e login) e encerra a sessão local.
    func deleteAccount(appleAuthorizationCode: String?) async throws
    /// A conta já entra com e-mail e senha (senão, quem veio do Google/Apple só cria uma senha).
    var hasPassword: Bool { get }
    /// Troca (ou cria) a senha. Com senha existente, confere a atual antes.
    func changePassword(current: String?, new: String) async throws
    func premiumSeatsLeft() async -> Int?
}

extension AuthServicing {
    /// Vagas do Premium Beta que restam (RPC `vagas_beta_restantes`); `nil` quando não deu para saber.
    func premiumSeatsLeft() async -> Int? { nil }
}

enum PasswordChangeError: Error, Equatable { case wrongCurrent }

final class SupabaseAuthService: AuthServicing {
    private let client: SupabaseClient

    init(client: SupabaseClient) {
        self.client = client
    }

    func signIn(email: String, password: String) async throws {
        _ = try await client.auth.signIn(email: email.trimmingCharacters(in: .whitespaces), password: password)
    }

    func sendPhoneCode(to phone: String) async throws {
        try await client.auth.signInWithOTP(phone: PhoneNumber.e164(phone))
    }

    func verifyPhoneCode(phone: String, code: String) async throws {
        _ = try await client.auth.verifyOTP(phone: PhoneNumber.e164(phone), token: code, type: .sms)
    }

    func signUp(email: String, password: String) async throws -> SignUpOutcome {
        // Mesmos metadados do Register.jsx: o onboarding marca `onboarded = true` ao final.
        let response = try await client.auth.signUp(
            email: email.trimmingCharacters(in: .whitespaces),
            password: password,
            data: [
                "onboarded": .bool(false), "user_type": .null,
                "terms_accepted_at": .string(ISO8601DateFormatter().string(from: Date())),
                "terms_version": .string(AppConfig.termsVersion),
            ]
        )
        return response.session == nil ? .needsEmailCode : .signedIn
    }

    func verifySignUpCode(email: String, code: String) async throws {
        _ = try await client.auth.verifyOTP(email: email, token: code, type: .signup)
    }

    func resendSignUpCode(email: String) async throws {
        try await client.auth.resend(email: email, type: .signup)
    }

    func sendPasswordReset(email: String) async throws {
        // A redefinição acontece na página web (mesmo fluxo do app web).
        try await client.auth.resetPasswordForEmail(email, redirectTo: AppConfig.passwordResetURL)
    }

    func signInWithApple(idToken: String, rawNonce: String) async throws {
        _ = try await client.auth.signInWithIdToken(
            credentials: OpenIDConnectCredentials(provider: .apple, idToken: idToken, nonce: rawNonce)
        )
    }

    func signInWithGoogle() async throws {
        _ = try await client.auth.signInWithOAuth(provider: .google, redirectTo: AppConfig.authCallbackURL)
    }

    func completeOnboarding() async throws {
        _ = try await client.auth.update(user: UserAttributes(data: ["onboarded": .bool(true)]))
    }

    var usesAppleSignIn: Bool {
        client.auth.currentUser?.identities?.contains { $0.provider == "apple" } ?? false
    }

    var hasPassword: Bool {
        client.auth.currentUser?.identities?.contains { $0.provider == "email" } ?? false
    }

    func changePassword(current: String?, new: String) async throws {
        if hasPassword, let email = client.auth.currentUser?.email {
            do { _ = try await client.auth.signIn(email: email, password: current ?? "") }
            catch let error as URLError { throw error }
            catch { throw PasswordChangeError.wrongCurrent }
        }
        _ = try await client.auth.update(user: UserAttributes(password: new))
    }

    private struct RevokeBody: Encodable { let authorizationCode: String }
    private struct DeleteBody: Encodable { let confirm = true }

    func deleteAccount(appleAuthorizationCode: String?) async throws {
        if let code = appleAuthorizationCode, !code.isEmpty {
            // Melhor esforço: se a função não estiver configurada, a conta ainda é apagada (e o usuário pode
            // remover o app em Ajustes > Apple Account > Entrar com Apple).
            try? await client.functions.invoke("apple-revoke", options: FunctionInvokeOptions(body: RevokeBody(authorizationCode: code)))
        }
        try await client.functions.invoke("delete-account", options: FunctionInvokeOptions(body: DeleteBody()))
        // O usuário já não existe no servidor: só limpa a sessão do aparelho.
        try? await client.auth.signOut(scope: .local)
    }

    func signOut() async throws {
        try await client.auth.signOut()
    }

    func premiumSeatsLeft() async -> Int? {
        do {
            let seats: Int = try await client.rpc("vagas_beta_restantes").execute().value
            return seats
        } catch {
            return nil // o aviso aparece sem o contador
        }
    }
}
