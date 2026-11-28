import AuthenticationServices
import Foundation
import Supabase

/// Converte erros de autenticação em mensagens em português (mesmos textos do app web quando existem).
enum AuthErrorMessage {
    enum Context {
        case emailLogin, sendPhoneCode, verifyCode, signUp, resendCode, passwordReset, social, onboarding
    }

    /// `true` quando o próprio usuário cancelou (fechou a folha da Apple ou do Google): não mostrar erro.
    static func isUserCancellation(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        if let apple = error as? ASAuthorizationError, apple.code == .canceled { return true }
        if let web = error as? ASWebAuthenticationSessionError, web.code == .canceledLogin { return true }
        return false
    }

    static func text(for error: Error, context: Context) -> String {
        if let urlError = error as? URLError,
           [.notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotFindHost].contains(urlError.code) {
            return "Sem conexão com a internet. Verifique sua rede e tente de novo."
        }

        if let authError = error as? AuthError {
            switch authError.errorCode {
            case .invalidCredentials: return "E-mail ou senha incorretos. Verifique suas credenciais."
            case .otpExpired: return "Código inválido ou já expirado. Tente novamente."
            case .emailNotConfirmed: return "Confirme seu e-mail antes de entrar."
            case .userAlreadyExists: return "Este e-mail já tem uma conta. Faça login."
            case .weakPassword: return "Senha muito fraca. Use pelo menos 6 caracteres."
            case .overEmailSendRateLimit: return "Muitas tentativas. Aguarde alguns minutos e tente de novo."
            case .smsSendFailed: return "Erro ao enviar o código para este celular."
            default: break
            }
        }

        return fallback(for: context)
    }

    static func fallback(for context: Context) -> String {
        switch context {
        case .emailLogin: "E-mail ou senha incorretos. Verifique suas credenciais."
        case .sendPhoneCode: "Erro ao enviar o código para este celular."
        case .verifyCode: "Código inválido ou já expirado. Tente novamente."
        case .signUp: "Falha ao criar conta."
        case .resendCode: "Erro ao reenviar o código."
        case .passwordReset: "Não foi possível enviar o e-mail de recuperação."
        case .social: "Não foi possível entrar. Tente novamente."
        case .onboarding: "Não foi possível concluir. Tente novamente."
        }
    }
}
