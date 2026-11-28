import Foundation
import Observation
import Supabase

/// Container de dependências do app, injetado via `.environment()`.
/// Serviços entram aqui como protocolos para que os ViewModels possam ser testados com mocks.
@Observable
final class AppEnvironment {
    let supabase: SupabaseClient
    var selectedTab: AppTab

    init(supabase: SupabaseClient, selectedTab: AppTab = .home) {
        self.supabase = supabase
        self.selectedTab = selectedTab
    }

    static func live() -> AppEnvironment {
        let client = SupabaseClient(
            supabaseURL: AppConfig.supabaseURL,
            supabaseKey: AppConfig.supabaseAnonKey
        )
        return AppEnvironment(supabase: client, selectedTab: DebugLaunch.initialTab ?? .home)
    }
}
