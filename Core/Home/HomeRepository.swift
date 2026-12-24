import Foundation
import Supabase

/// Conteúdo da Home (promoções, notícias, agenda). Protocolo para permitir mocks e dados de exemplo.
protocol HomeContentRepository: Sendable {
    /// Anúncio do topo (`is_top_ad`, ativo, o mais recente).
    func topAd() async throws -> Promotion?
    /// "Promoções ativas": alertas urgentes e ofertas normais, sem o anúncio do topo.
    func activePromotions() async throws -> [Promotion]
    /// "Alertas de desconto" (tabela `promotions`), só os que ainda não encerraram.
    func discountAlerts() async throws -> [Promotion]
    func news(category: NewsCategory) async throws -> [NewsArticle]
    /// Próximos eventos, do mais perto para o mais longe.
    func upcomingEvents() async throws -> [CityEvent]
}

struct SupabaseHomeRepository: HomeContentRepository {
    let client: SupabaseClient

    func topAd() async throws -> Promotion? {
        let rows: [Lossy<Promotion>] = try await client
            .from("merchant_promotions")
            .select()
            .eq("is_top_ad", value: true)
            .eq("status", value: "active")
            .order("created_at", ascending: false)
            .limit(1)
            .execute()
            .value
        return rows.compactMap(\.value).first
    }

    func activePromotions() async throws -> [Promotion] {
        let rows: [Lossy<Promotion>] = try await client
            .from("merchant_promotions")
            .select("*, merchants(name)")
            .eq("is_top_ad", value: false)
            .in("status", values: ["active", "true"])
            .order("created_at", ascending: false)
            .limit(15)
            .execute()
            .value
        return rows.compactMap(\.value).filter { !$0.isExpired() }
    }

    func discountAlerts() async throws -> [Promotion] {
        let rows: [Lossy<Promotion>] = try await client
            .from("promotions")
            .select("*, merchants(name)")
            .order("created_at", ascending: false)
            .limit(20)
            .execute()
            .value
        // Igual ao web: só vale quem não tem `end_time` ou ainda não encerrou.
        return rows.compactMap(\.value).filter { !$0.isExpired() }
    }

    func news(category: NewsCategory) async throws -> [NewsArticle] {
        let base = client.from("news_articles").select()
        let rows: [Lossy<NewsArticle>]
        if let value = category.filterValue {
            rows = try await base.eq("category", value: value)
                .order("created_at", ascending: false).limit(8).execute().value
        } else {
            rows = try await base.order("created_at", ascending: false).limit(8).execute().value
        }
        return rows.compactMap(\.value)
    }

    func upcomingEvents() async throws -> [CityEvent] {
        let today = GuideContextText.isoToday()
        let rows: [Lossy<CityEvent>] = try await client
            .from("events")
            .select()
            .in("status", values: ["ativo", "esgotado"])
            .or("date.gte.\(today),end_date.gte.\(today)")
            .order("date", ascending: true)
            .limit(30)
            .execute()
            .value
        return CityEvent.agenda(rows.compactMap(\.value))
    }
}

// MARK: - Ganchos para depois (hoje inativos)

/// Contagem de cliques do banner. O web faz `update` direto na tabela; no iPhone isso exige uma função no
/// servidor (RPC/Edge Function) em vez de escrita anônima. Enquanto não existir, nada é contado.
protocol PromoClickTracking: Sendable {
    func trackClick(promotionID: String) async
}

struct NoopPromoClickTracker: PromoClickTracking {
    func trackClick(promotionID: String) async {}
}

/// Pagamento/resgate de promoção ("Pagamento rápido" em Itacoins no web, hoje apenas simulado).
/// Fica desligado até existir um fluxo real; a UI só mostra o botão quando `isAvailable` é verdadeiro.
protocol PromoRedeeming: Sendable {
    var isAvailable: Bool { get }
    func redeem(promotion: Promotion, amount: Decimal) async throws
}

struct UnavailablePromoRedeemer: PromoRedeeming {
    var isAvailable: Bool { false }
    func redeem(promotion: Promotion, amount: Decimal) async throws {
        throw PromoRedeemError.notAvailable
    }
}

enum PromoRedeemError: Error, Equatable {
    case notAvailable
}
