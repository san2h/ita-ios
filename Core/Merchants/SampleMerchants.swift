#if DEBUG
import Foundation

/// Dados fictícios para prints do CI e previews (nunca vão para o app de produção).
enum SampleMerchants {
    static let preselectID = "s2"

    static let all: [Merchant] = [
        Merchant(id: "s1", name: "Pizzaria Exemplo", category: "Pizzarias", address: "Rua das Flores, 20",
                 latitude: -14.2790, longitude: -38.9970, isPartner: true),
        Merchant(id: "s2", name: "Restaurante Exemplo", category: "Restaurantes", address: "Rua Pedro Longo, 100",
                 latitude: -14.2776, longitude: -38.9945, isPartner: true),
        Merchant(id: "s3", name: "Praia da Concha (exemplo)", category: "Praias", address: "Itacaré, Bahia",
                 latitude: -14.2810, longitude: -38.9990),
        Merchant(id: "s4", name: "Café Exemplo", category: "Café", address: "Rua Lodônio Almeida, 15",
                 latitude: -14.2770, longitude: -38.9962),
        Merchant(id: "s5", name: "Pousada Exemplo", category: "Hospedagem", address: "Rua Beira Rio, 5",
                 latitude: -14.2800, longitude: -38.9935),
        Merchant(id: "s6", name: "Mercado Exemplo", category: "Mercados", address: "Av. Principal, 300",
                 latitude: -14.2760, longitude: -38.9950),
        Merchant(id: "s7", name: "Posto Exemplo", category: "Postos", address: "Rodovia BA-654",
                 latitude: -14.2830, longitude: -38.9920),
        Merchant(id: "s8", name: "Academia Exemplo", category: "Academia", address: "Rua do Farol, 8",
                 latitude: -14.2785, longitude: -38.9930),
        Merchant(id: "s9", name: "Açaí Exemplo", category: "Açaí", address: "Praça Central, 1",
                 latitude: -14.2795, longitude: -38.9955, isPartner: true),
    ]
}

struct SampleMerchantRepository: MerchantRepository {
    func cachedMerchants() -> [Merchant] { SampleMerchants.all }
    func fetchMerchants() async throws -> [Merchant] { SampleMerchants.all }
}
#endif
