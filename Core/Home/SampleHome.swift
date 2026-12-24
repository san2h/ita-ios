#if DEBUG
import Foundation

/// Conteúdo fictício da Home para prints do CI e previews (nenhum dado real).
struct SampleHomeRepository: HomeContentRepository {
    var isEmpty = false
    /// Com anúncio, o topo mostra o banner; sem, o parceiro em destaque.
    var hasTopAd = false

    func topAd() async throws -> Promotion? {
        isEmpty || !hasTopAd ? nil : Promotion(id: "ad1", title: "Mergulho no Farol (exemplo)",
                                  description: "Passeios de barco com 20% de desconto até domingo.")
    }

    func activePromotions() async throws -> [Promotion] {
        guard !isEmpty else { return [] }
        return [
            Promotion(id: "p1", title: "Flash: açaí em dobro", description: "Só hoje na Praça Central.",
                      promoType: "push_general", createdAt: Date().addingTimeInterval(-3_600), durationHours: 3),
            Promotion(id: "p2", title: "Moqueca para dois", merchantName: "Restaurante Exemplo", discountValue: "15% OFF"),
            Promotion(id: "p3", title: "Aula de surf iniciante", merchantName: "Escola Exemplo", couponCode: "ONDA10"),
        ]
    }

    func discountAlerts() async throws -> [Promotion] {
        guard !isEmpty else { return [] }
        return [
            Promotion(id: "d1", title: "Pizza grande com refri", description: "Válido para retirada no balcão.",
                      merchantName: "Pizzaria Exemplo", endTime: Date().addingTimeInterval(5 * 3_600)),
            Promotion(id: "d2", title: "Diária com café da manhã", description: "Pousada com vista para o rio.",
                      merchantName: "Pousada Exemplo", endTime: Date().addingTimeInterval(30 * 3_600)),
        ]
    }

    func news(category: NewsCategory) async throws -> [NewsArticle] {
        guard !isEmpty else { return [] }
        return [
            NewsArticle(id: "n1", title: "Festival de surf reúne atletas na Tiririca (exemplo)",
                        summary: "Competição amadora acontece no fim de semana, com entrada gratuita.",
                        category: "esportes", createdAt: Date().addingTimeInterval(-7_200)),
            NewsArticle(id: "n2", title: "Feira de artesanato volta ao centro histórico (exemplo)",
                        summary: "Mais de 30 expositores locais na Praça São Miguel.",
                        category: "eventos", createdAt: Date().addingTimeInterval(-86_400)),
            NewsArticle(id: "n3", title: "A história do porto do cacau (exemplo)",
                        category: "historias", createdAt: Date().addingTimeInterval(-172_800)),
        ]
    }

    func upcomingEvents() async throws -> [CityEvent] {
        guard !isEmpty else { return [] }
        return [
            CityEvent(id: "e1", title: "Roda de samba na Ribeira (exemplo)", dateText: "2026-12-25",
                      category: "show", location: "Praia da Ribeira"),
            CityEvent(id: "e2", title: "Campeonato de surf (exemplo)", dateText: "2026-12-27",
                      category: "outro", location: "Saída da Concha"),
            CityEvent(id: "e3", title: "Cinema na praça (exemplo)", dateText: "2026-12-30",
                      category: "cultural", location: "Praça Central"),
        ]
    }
}

struct SampleWeatherService: WeatherServicing {
    func current() async -> SeaConditions? {
        SeaConditions(
            waveHeight: 1.2, wavePeriod: 10, swellDirection: "SE", swellDegrees: 135, energyKJ: 504,
            windKnots: 6, windDirection: "NNE", windDegrees: 22, airTemperature: 28, condition: "Ensolarado",
            moonPhase: "Crescente",
            tide: TideState(direction: .rising, nextTime: "14:32", nextHeight: 1.8, percent: 72),
            updatedAt: Date()
        )
    }

    func forecast(days: Int) async -> [SeaDayForecast] { [] }
}
#endif
