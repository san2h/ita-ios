import Foundation
import Supabase

/// Programa de fidelidade, lado do cliente. Tudo passa por funções do banco (`20261218170000_fidelidade_base.sql` no repo web).
protocol LoyaltyRepository: Sendable {
    func cards() async throws -> [LoyaltyCard]
    func notices() async throws -> [LoyaltyNotice]
    func markRead(ids: [String]) async throws
    func promotions(merchantID: String) async throws -> [LoyaltyPromotion]
    func customerCode() async throws -> LoyaltyCustomerCode
    /// Sem posição o usuário entra no programa, mas não ganha a visita do dia.
    func join(merchantID: String, token: String, position: (lat: Double, lng: Double, accuracy: Double)?) async throws -> LoyaltyVisit
    func leave(merchantID: String) async throws
}

struct SupabaseLoyaltyRepository: LoyaltyRepository {
    let client: SupabaseClient

    private struct Merchant: Encodable { let p_merchant: String }
    private struct Limit: Encodable { let p_limite = 50 }
    private struct IDs: Encodable { let p_ids: [String] }
    private struct Join: Encodable {
        let p_merchant: String
        let p_token: String
        let p_lat: Double?
        let p_lng: Double?
        let p_precisao: Double?
    }

    func cards() async throws -> [LoyaltyCard] {
        let rows: [Lossy<LoyaltyCard>] = try await client.rpc("fidelidade_meus_cartoes").execute().value
        return rows.compactMap(\.value)
    }

    func notices() async throws -> [LoyaltyNotice] {
        let rows: [Lossy<LoyaltyNotice>] = try await client.rpc("fidelidade_meus_avisos", params: Limit()).execute().value
        return rows.compactMap(\.value)
    }

    func markRead(ids: [String]) async throws {
        try await client.rpc("fidelidade_avisos_marcar_lidos", params: IDs(p_ids: ids)).execute()
    }

    func promotions(merchantID: String) async throws -> [LoyaltyPromotion] {
        let rows: [Lossy<LoyaltyPromotion>] = try await client.rpc("fidelidade_promocoes_do_cartao", params: Merchant(p_merchant: merchantID)).execute().value
        return rows.compactMap(\.value)
    }

    func customerCode() async throws -> LoyaltyCustomerCode {
        try await client.rpc("fidelidade_qr_cliente_gerar").execute().value
    }

    func join(merchantID: String, token: String, position: (lat: Double, lng: Double, accuracy: Double)?) async throws -> LoyaltyVisit {
        try await client.rpc("fidelidade_entrar_por_qr", params: Join(p_merchant: merchantID, p_token: token, p_lat: position?.lat,
                                                                      p_lng: position?.lng, p_precisao: position?.accuracy)).execute().value
    }

    func leave(merchantID: String) async throws {
        try await client.rpc("fidelidade_sair", params: Merchant(p_merchant: merchantID)).execute()
    }
}

#if DEBUG
/// Dados fictícios (prints do CI).
struct SampleLoyaltyRepository: LoyaltyRepository {
    func cards() async throws -> [LoyaltyCard] {
        [LoyaltyCard(merchantID: "m1", merchantName: "Restaurante Mar Aberto", stamps: 7, goal: 10, reward: "1 sobremesa", visits: 7, level: .prata,
                     levelBenefit: "10% às terças", nextLevel: .ouro, visitsToNextLevel: 8),
         LoyaltyCard(merchantID: "m2", merchantName: "Café do Porto", stamps: 5, goal: 5, reward: "1 cappuccino", visits: 5, level: .bronze)]
    }
    func notices() async throws -> [LoyaltyNotice] {
        [LoyaltyNotice(id: "n1", merchantName: "Café do Porto", title: "Bolo novo na casa", message: "Prove o bolo de cacau hoje à tarde.")]
    }
    func markRead(ids: [String]) async throws {}
    func promotions(merchantID: String) async throws -> [LoyaltyPromotion] { [LoyaltyPromotion(id: "p1", title: "Suco em dobro", details: "De segunda a quinta.")] }
    func customerCode() async throws -> LoyaltyCustomerCode { LoyaltyCustomerCode(code: "A1B2C3D4E5", expiresAt: Date().addingTimeInterval(120)) }
    func join(merchantID: String, token: String, position: (lat: Double, lng: Double, accuracy: Double)?) async throws -> LoyaltyVisit { LoyaltyVisit(isOK: true) }
    func leave(merchantID: String) async throws {}
}
#endif
