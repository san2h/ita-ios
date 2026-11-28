import Foundation

/// Traduz uma ação do Guia IA em algo que o app sabe fazer.
/// Só rotas da whitelist `AppRoute.llmAllowedPaths` são aceitas (CLAUDE.md #5): o LLM nunca navega para
/// um caminho que não esteja na lista, mesmo que escreva a tag corretamente.
enum GuideActionOutcome: Equatable {
    case showTab(AppTab, mapCategory: String?)
    case openWeb(URL)
    case ignored
}

enum GuideActionRouter {
    static func outcome(for action: GuideAction) -> GuideActionOutcome {
        switch action {
        case let .map(category, _):
            return .showTab(.map, mapCategory: MerchantFilter.chipID(for: category))
        case let .preview(path, _), let .nav(path, _):
            guard let route = AppRoute(llmPath: path) else { return .ignored }
            switch route {
            case let .map(category): return .showTab(.map, mapCategory: category)
            case .premium: return .showTab(.premium, mapCategory: nil)
            case .profile: return .showTab(.profile, mapCategory: nil)
            case let .notYetAvailable(path, _):
                guard let url = URL(string: path, relativeTo: AppConfig.webBaseURL)?.absoluteURL else { return .ignored }
                return .openWeb(url)
            }
        }
    }
}
