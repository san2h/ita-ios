import SwiftUI

/// Estilo visual por categoria de comércio.
struct CategoryStyle: Equatable {
    let background: Color
    let border: Color
    let emoji: String
}

/// Categoria de `merchants` (espelho de `src/lib/categorias.js`). `id` é o valor gravado; `terms` reconhece as
/// variações antigas ("Pousada", "restaurante", "Cultura, Cafés"), sem acento e sem caixa.
struct MerchantGroup: Equatable {
    let id: String
    let label: String
    let symbol: String
    let style: CategoryStyle
    let terms: [String]

    init(_ id: String, _ label: String, _ symbol: String, _ emoji: String, _ background: UInt32, _ border: UInt32, _ terms: [String]) {
        self.id = id; self.label = label; self.symbol = symbol; self.terms = terms
        style = CategoryStyle(background: Color(hex: background), border: Color(hex: border), emoji: emoji)
    }
}

enum MerchantCategory {
    static let groups: [MerchantGroup] = [
        MerchantGroup("Praias", "Praias", "beach.umbrella.fill", "🏖️", 0x064E3B, 0x34D399, ["praia"]),
        MerchantGroup("Restaurantes", "Restaurantes", "fork.knife", "🍽️", 0x7C2D12, 0xFB923C,
                      ["restaurante", "gastronomia", "alimentacao", "lanchonete", "hamburgueria", "comida"]),
        MerchantGroup("Pizzarias", "Pizzarias", "fork.knife.circle.fill", "🍕", 0x7F1D1D, 0xF87171, ["pizza"]),
        MerchantGroup("Açaí", "Açaí", "takeoutbag.and.cup.and.straw.fill", "🍧", 0x581C87, 0xC084FC, ["acai", "sorvete", "sorveteria"]),
        MerchantGroup("Cafés", "Cafés", "cup.and.saucer.fill", "☕", 0x713F12, 0xFACC15, ["cafe", "cafeteria", "padaria", "doceria"]),
        MerchantGroup("Bares", "Bares", "wineglass.fill", "🍹", 0x701A75, 0xE879F9, ["bar", "bares", "quiosque", "pub", "drinks"]),
        MerchantGroup("Praças", "Praças", "tree.fill", "🌳", 0x14532D, 0x4ADE80, ["praca", "parque", "mirante"]),
        MerchantGroup("Cultura", "Cultura", "building.columns.fill", "🎭", 0x831843, 0xF472B6, ["cultura", "museu", "galeria"]),
        MerchantGroup("Hospedagem", "Hospedagem", "bed.double.fill", "🛏️", 0x312E81, 0x818CF8,
                      ["hospedagem", "pousada", "hotel", "hoteis", "hostel", "resort", "chale", "camping", "flat", "apart", "airbnb", "bnb"]),
        MerchantGroup("Mercados", "Mercados", "cart.fill", "🛒", 0x1E3A8A, 0x60A5FA, ["mercado", "supermercado", "mercearia", "feira"]),
        MerchantGroup("Comércio", "Comércio", "bag.fill", "🛍️", 0x134E4A, 0x2DD4BF,
                      ["comercio", "loja", "moda", "varejo", "boutique", "artesanato"]),
        MerchantGroup("Serviços", "Serviços", "safari.fill", "🧭", 0x1E293B, 0x94A3B8, ["servico", "passeio", "turismo", "aventura", "transfer"]),
        MerchantGroup("Agência", "Agências", "map.circle.fill", "🧭", 0x0C4A6E, 0x38BDF8, ["agencia"]),
        MerchantGroup("Escola de Surf", "Escolas de surf", "figure.surfing", "🏄", 0x134E4A, 0x5EEAD4, ["escola de surf", "surf school", "escola surf"]),
        MerchantGroup("Academia", "Academias", "dumbbell.fill", "🏋️", 0x881337, 0xFB7185, ["academia", "crossfit"]),
        MerchantGroup("Postos", "Postos", "fuelpump.fill", "⛽", 0x450A0A, 0xEF4444, ["posto", "combustivel", "gasolina"]),
        MerchantGroup("Oficinas", "Oficinas", "wrench.and.screwdriver.fill", "🔧", 0x3F3F46, 0xA1A1AA, ["oficina", "mecanic"]),
        MerchantGroup("Reforma", "Construção", "hammer.fill", "🔨", 0x422006, 0xF59E0B, ["reforma", "construcao"]),
        MerchantGroup("Polícia", "Segurança", "shield.lefthalf.filled", "🚓", 0x0C4A6E, 0x38BDF8, ["policia", "seguranca", "delegacia"]),
    ]

    static let fallbackStyle = CategoryStyle(background: Color(hex: 0x0A1428), border: Color(hex: 0x22D3EE), emoji: "📍")

    /// Categorias públicas que ganham o pino grande mesmo sem serem parceiras.
    static let highlightedPublic: Set<String> = ["Praias", "Cultura", "Polícia", "Postos"]

    static func normalized(_ raw: String?) -> String {
        (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func plain(_ raw: String?) -> String {
        normalized(raw).folding(options: .diacriticInsensitive, locale: Locale(identifier: "pt_BR"))
    }

    /// Termos curtos ("bar", "cafe") só valem como palavra inteira, aceitando plural.
    private static func matches(_ text: String, _ term: String) -> Bool {
        if term.count >= 5 { return text.contains(term) }
        return text.range(of: "(^|[^a-z])\(term)(e?s)?([^a-z]|$)", options: .regularExpression) != nil
    }

    /// Todas as categorias a que um valor de `merchants.category` pertence.
    static func groups(for category: String?) -> [MerchantGroup] {
        let text = plain(category)
        guard !text.isEmpty else { return [] }
        return groups.filter { group in plain(group.id) == text || group.terms.contains { matches(text, $0) } }
    }

    /// `filter` pode ser um id ("Hospedagem") ou uma palavra solta ("pousada", vinda do Guia IA).
    static func belongs(_ category: String?, to filter: String) -> Bool {
        let target = groups(for: filter).map(\.id)
        if target.isEmpty { return plain(category).contains(plain(filter)) }
        return groups(for: category).contains { target.contains($0.id) }
    }

    /// Regra do pino grande: parceiro OU categoria pública destacada.
    static func usesLargePin(category: String?, isPartner: Bool) -> Bool {
        isPartner || groups(for: category).contains { highlightedPublic.contains($0.id) }
    }

    static func style(for category: String?) -> CategoryStyle { groups(for: category).first?.style ?? fallbackStyle }
}
