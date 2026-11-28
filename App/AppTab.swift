import Foundation

/// Abas do MVP. No app web a barra é Mapa · Feed · +iTACARÉ · +iTA · Painel;
/// no iOS o Feed dá lugar ao Guia IA e o Painel ao Perfil (Feed e Painel ficam para versões seguintes).
enum AppTab: String, CaseIterable, Identifiable {
    case home
    case map
    case guide
    case premium
    case profile

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "Início"
        case .map: "Mapa"
        case .guide: "Guia IA"
        case .premium: "+iTA"
        case .profile: "Perfil"
        }
    }

    var systemImage: String {
        switch self {
        case .home: "house.fill"
        case .map: "map.fill"
        case .guide: "sparkles"
        case .premium: "crown.fill"
        case .profile: "person.crop.circle.fill"
        }
    }
}
