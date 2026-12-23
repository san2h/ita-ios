import Foundation
import Supabase

/// Mensagens escritas para o usuário pelas funções do banco (`raise exception '...'` → código P0001).
/// Outros erros do Postgres são técnicos e não devem aparecer na tela.
enum ServerMessage {
    static func text(from error: Error) -> String? {
        guard let error = error as? PostgrestError, error.code == "P0001" || error.code == "42501",
              !error.message.isEmpty, !error.message.lowercased().contains("permission denied"),
              !error.message.lowercased().contains("row-level security") else { return nil }
        return error.message
    }
}
