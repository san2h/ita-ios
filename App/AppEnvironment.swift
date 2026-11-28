import Foundation
import Observation
import Supabase

/// Container de dependências do app, injetado via `.environment()`.
/// Serviços entram aqui como protocolos para que os ViewModels possam ser testados com mocks.
@MainActor
@Observable
final class AppEnvironment {
    let supabase: SupabaseClient
    let auth: AuthServicing
    let session: SessionStore
    var selectedTab: AppTab
    /// Folha de login aberta (disparada por telas que exigem conta).
    var isPresentingLogin = false

    init(supabase: SupabaseClient, auth: AuthServicing, session: SessionStore, selectedTab: AppTab = .home) {
        self.supabase = supabase
        self.auth = auth
        self.session = session
        self.selectedTab = selectedTab
    }

    static func live() -> AppEnvironment {
        let client = SupabaseClient(
            supabaseURL: AppConfig.supabaseURL,
            supabaseKey: AppConfig.supabaseAnonKey,
            options: SupabaseClientOptions(
                auth: .init(
                    redirectToURL: AppConfig.authCallbackURL,
                    emitLocalSessionAsInitialSession: true
                )
            )
        )
        let session: SessionStore
        #if DEBUG
        if let preview = DebugLaunch.previewSession {
            session = preview
        } else {
            session = SessionStore(client: client)
        }
        #else
        session = SessionStore(client: client)
        #endif
        return AppEnvironment(
            supabase: client,
            auth: SupabaseAuthService(client: client),
            session: session,
            selectedTab: DebugLaunch.initialTab ?? .home
        )
    }

    /// Pede login quando a ação exige conta. Retorna `true` se já está logado.
    @discardableResult
    func requireAccount() -> Bool {
        if session.state == .signedIn { return true }
        isPresentingLogin = true
        return false
    }
}
