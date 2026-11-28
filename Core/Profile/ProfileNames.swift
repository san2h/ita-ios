import Foundation
import Supabase

/// Busca nomes de exibição por id (para listas como "Usuários bloqueados").
protocol ProfileNaming: Sendable {
    func names(for ids: [String]) async -> [String: String]
}

struct SupabaseProfileNames: ProfileNaming {
    let client: SupabaseClient

    private struct Row: Decodable { let id: String?; let full_name: String? }

    func names(for ids: [String]) async -> [String: String] {
        guard !ids.isEmpty,
              let rows: [Row] = try? await client.from("profiles").select("id, full_name").in("id", values: ids).execute().value
        else { return [:] }
        return Dictionary(rows.compactMap { row in
            guard let id = row.id, let name = row.full_name, !name.isEmpty else { return nil }
            return (id.lowercased(), name)
        }, uniquingKeysWith: { first, _ in first })
    }
}
