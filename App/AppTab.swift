import Foundation

/// Abas, na ordem da barra do Android: Mapa · Feed · +iTACARÉ · +iTA · Painel.
/// O Feed ainda não existe no iPhone; o Guia IA fica no lugar dele.
enum AppTab: String, CaseIterable, Identifiable {
    case map
    case guide
    case home
    case premium
    case profile

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "+iTACARÉ"
        case .map: "Mapa"
        case .guide: "Guia IA"
        case .premium: "+iTA"
        case .profile: "Painel"
        }
    }

    /// Nome do ícone em `AppIcon`.
    var icon: String {
        switch self {
        case .home: "farol"
        case .map: "map"
        case .guide: "sparkles"
        case .premium: "crown"
        case .profile: "layout-dashboard"
        }
    }
}
