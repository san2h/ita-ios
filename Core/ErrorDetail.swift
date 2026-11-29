import Foundation
import Supabase

/// Texto curto e legível da causa de uma falha (para o usuário ver "permissão negada" em vez de só "sem conexão").
enum ErrorDetail {
    static func text(_ error: Error) -> String {
        if let postgrest = error as? PostgrestError {
            var parts: [String] = []
            if let code = postgrest.code, !code.isEmpty { parts.append(code) }
            parts.append(postgrest.message)
            return parts.joined(separator: ": ")
        }
        if error is URLError { return "Sem internet ou servidor indisponível (\((error as NSError).code))." }
        return error.localizedDescription
    }
}
