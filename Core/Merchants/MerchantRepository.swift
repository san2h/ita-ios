import Foundation
import Supabase

/// Fonte dos comércios. Protocolo para permitir mocks e dados de exemplo.
protocol MerchantRepository {
    /// Última cópia salva no aparelho (instantâneo, funciona offline).
    func cachedMerchants() -> [Merchant]
    /// Busca no servidor e atualiza a cópia local.
    func fetchMerchants() async throws -> [Merchant]
}

final class SupabaseMerchantRepository: MerchantRepository {
    private let client: SupabaseClient
    private let cache: MerchantCache

    init(client: SupabaseClient, cache: MerchantCache = MerchantCache()) {
        self.client = client
        self.cache = cache
    }

    func cachedMerchants() -> [Merchant] {
        cache.load()
    }

    func fetchMerchants() async throws -> [Merchant] {
        // Mesma consulta do web: todos os comércios, sem filtro.
        let rows: [LossyMerchant] = try await client
            .from("merchants")
            .select()
            .execute()
            .value
        let merchants = rows.compactMap(\.value)
        // Não sobrescreve uma boa cópia com uma resposta vazia.
        if !merchants.isEmpty { cache.save(merchants) }
        return merchants
    }
}
