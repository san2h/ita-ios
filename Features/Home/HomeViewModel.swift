import Foundation
import Observation

/// Estado de uma seção da Home. Cada seção carrega e falha sozinha: uma seção vazia ou com erro
/// simplesmente não aparece, sem derrubar o restante da tela.
enum SectionState<Value> {
    case loading
    case loaded(Value)
    case failed

    var value: Value? {
        if case let .loaded(value) = self { return value }
        return nil
    }
}

@MainActor
@Observable
final class HomeViewModel {
    private(set) var topAd: SectionState<Promotion?> = .loading
    private(set) var conditions: SeaConditions?
    private(set) var isLoadingConditions = true
    private(set) var discountAlerts: SectionState<[Promotion]> = .loading
    private(set) var partners: SectionState<[Merchant]> = .loading
    /// Parceiros do espaço do anúncio, em ordem sorteada (a mesma enquanto a lista não muda).
    private(set) var spotlight: [Merchant] = []
    private(set) var promotions: SectionState<[Promotion]> = .loading
    private(set) var news: SectionState<[NewsArticle]> = .loading
    private(set) var events: SectionState<[CityEvent]> = .loading
    private(set) var newsCategory: NewsCategory = .all

    /// Máximo de parceiros no carrossel (igual ao `limit(10)` do web).
    nonisolated static let partnerLimit = 10

    private let content: HomeContentRepository
    private let merchants: MerchantRepository
    private let weather: WeatherServicing

    init(content: HomeContentRepository, merchants: MerchantRepository, weather: WeatherServicing) {
        self.content = content
        self.merchants = merchants
        self.weather = weather
    }

    private func showPartners(_ state: SectionState<[Merchant]>) {
        partners = state
        let candidates = PartnerSpotlight.candidates(state.value ?? [])
        guard Set(candidates.map(\.id)) != Set(spotlight.map(\.id)) else { return }
        spotlight = candidates.shuffled()
    }

    /// Parceiros em destaque: `is_partner`, em ordem alfabética, até 10.
    nonisolated static func featuredPartners(from merchants: [Merchant]) -> [Merchant] {
        Array(
            merchants
                .filter(\.isPartner)
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
                .prefix(partnerLimit)
        )
    }

    func load() async {
        // Parceiros: mostra primeiro o que já está salvo no aparelho.
        if case .loading = partners {
            let cached = Self.featuredPartners(from: merchants.cachedMerchants())
            if !cached.isEmpty { showPartners(.loaded(cached)) }
        }

        async let ad = settle { try await self.content.topAd() }
        async let alerts = settle { try await self.content.discountAlerts() }
        async let promos = settle { try await self.content.activePromotions() }
        async let eventList = settle { try await self.content.upcomingEvents() }
        async let newsList = settle { try await self.content.news(category: self.newsCategory) }
        async let partnerList = settle { () -> [Merchant] in
            let all = try await self.merchants.fetchMerchants()
            return Self.featuredPartners(from: all)
        }
        async let sea = weather.current()

        topAd = await ad
        discountAlerts = await alerts
        promotions = await promos
        events = await eventList
        news = await newsList
        let freshPartners = await partnerList
        // Se a rede falhar e já há parceiros do cache, mantém o cache.
        if case .loaded = freshPartners { showPartners(freshPartners) } else if partners.value == nil { partners = .failed }
        conditions = await sea
        isLoadingConditions = false
    }

    func selectNewsCategory(_ category: NewsCategory) async {
        guard category != newsCategory else { return }
        newsCategory = category
        news = .loading
        news = await settle { try await self.content.news(category: category) }
    }

    private func settle<T>(_ work: @escaping () async throws -> T) async -> SectionState<T> {
        do {
            return .loaded(try await work())
        } catch {
            return .failed
        }
    }
}
