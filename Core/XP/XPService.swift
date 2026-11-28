import Foundation
import Supabase

/// XP sempre vem do servidor (RPC `award_xp`, regras na tabela `xp_rules`); o app só pede.
protocol XPAwarding: Sendable {
    /// Nunca lança: falha vira `awarded = false`.
    func award(action: String, reference: String?) async -> XPAward
}

private struct AwardParams: Encodable {
    let action: String
    let reference: String?

    enum CodingKeys: String, CodingKey { case action = "p_action", reference = "p_reference" }

    // `p_reference` precisa ir como null (e não ser omitido) para casar com a assinatura da função.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(action, forKey: .action)
        try c.encode(reference, forKey: .reference)
    }
}

struct SupabaseXPService: XPAwarding {
    let client: SupabaseClient

    func award(action: String, reference: String?) async -> XPAward {
        do {
            return try await client.rpc("award_xp", params: AwardParams(action: action, reference: reference)).execute().value
        } catch {
            return XPAward(awarded: false)
        }
    }
}
