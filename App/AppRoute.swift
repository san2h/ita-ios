import Foundation

/// Rotas navegáveis do app.
///
/// `init?(llmPath:)` é a whitelist das rotas que o Guia IA pode sugerir via tags `[PREVIEW:/rota|…]`
/// e `[NAV:/rota|…]`. Espelha `ROTAS_PERMITIDAS` de `src/lib/guiaIARoutes.js` no app web:
/// qualquer rota fora da lista é recusada (retorna `nil`).
enum AppRoute: Hashable {
    case map(category: String?)
    case premium(tab: String?)
    case profile
    /// Rota válida no app web, mas ainda não implementada no iOS.
    case notYetAvailable(path: String, description: String)

    /// Espelho de `ROTAS_PERMITIDAS` (web). Manter sincronizado.
    static let llmAllowedPaths: [String: String] = [
        "/events": "Ver agenda de eventos",
        "/rentals": "Ver imóveis para alugar",
        "/promotions": "Ver promoções ativas",
        "/rides": "Ver caronas disponíveis",
        "/delivery": "Pedir delivery",
        "/explore": "Abrir mapa de Itacaré",
        "/profile": "Ir para o perfil",
        "/premium": "Ver sessão Premium",
        "/clubs": "Ver clubes de vantagem",
        "/tickets": "Comprar ingressos",
        "/ranking": "Ver ranking de pontos",
        "/marketplace": "Ver marketplace",
        "/jobs": "Ver vagas de emprego",
        "/lora-chat": "Abrir o Lora Chat",
    ]

    init?(llmPath rawPath: String) {
        let path = rawPath
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard let description = Self.llmAllowedPaths[path] else { return nil }

        switch path {
        case "/explore": self = .map(category: nil)
        case "/premium": self = .premium(tab: nil)
        case "/profile": self = .profile
        default: self = .notYetAvailable(path: path, description: description)
        }
    }
}
