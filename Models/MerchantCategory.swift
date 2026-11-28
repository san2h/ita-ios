import SwiftUI

/// Estilo visual por categoria de comércio. Espelha `corPara()` de `MapExplore.jsx`.
struct CategoryStyle: Equatable {
    let background: Color
    let border: Color
    let emoji: String
}

enum MerchantCategory {
    /// Categorias públicas que ganham o pino grande mesmo sem serem parceiras.
    static let highlightedPublic: Set<String> = ["praias", "cultura", "polícia", "postos"]

    static func normalized(_ raw: String?) -> String {
        (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Regra do pino grande: parceiro OU categoria pública destacada.
    static func usesLargePin(category: String?, isPartner: Bool) -> Bool {
        isPartner || highlightedPublic.contains(normalized(category))
    }

    static func style(for category: String?) -> CategoryStyle {
        switch normalized(category) {
        case "restaurantes": CategoryStyle(background: Color(hex: 0x7C2D12), border: Color(hex: 0xFB923C), emoji: "🍽️")
        case "pizzarias": CategoryStyle(background: Color(hex: 0x7F1D1D), border: Color(hex: 0xF87171), emoji: "🍕")
        case "açaí": CategoryStyle(background: Color(hex: 0x581C87), border: Color(hex: 0xC084FC), emoji: "🍇")
        case "praias": CategoryStyle(background: Color(hex: 0x064E3B), border: Color(hex: 0x34D399), emoji: "🏖️")
        case "café", "cafés": CategoryStyle(background: Color(hex: 0x713F12), border: Color(hex: 0xFACC15), emoji: "☕")
        case "hospedagem": CategoryStyle(background: Color(hex: 0x312E81), border: Color(hex: 0x818CF8), emoji: "🏨")
        case "cultura": CategoryStyle(background: Color(hex: 0x831843), border: Color(hex: 0xF472B6), emoji: "🎭")
        case "mercados": CategoryStyle(background: Color(hex: 0x1E3A8A), border: Color(hex: 0x60A5FA), emoji: "🛒")
        case "postos": CategoryStyle(background: Color(hex: 0x450A0A), border: Color(hex: 0xEF4444), emoji: "⛽")
        case "polícia": CategoryStyle(background: Color(hex: 0x0C4A6E), border: Color(hex: 0x38BDF8), emoji: "🚓")
        case "academia": CategoryStyle(background: Color(hex: 0x881337), border: Color(hex: 0xFB7185), emoji: "🏋️")
        default: CategoryStyle(background: Color(hex: 0x0A1428), border: Color(hex: 0x22D3EE), emoji: "📍")
        }
    }
}
