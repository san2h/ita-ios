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
    let merchants: MerchantRepository
    let location: LocationService
    let aiConsent: AIConsentStore
    let guideChat: GuideChatViewModel
    let guideSpeech: GuideSpeechOutput
    let home: HomeViewModel
    let profile: ProfileViewModel
    let surf: SurfViewModel
    let clubs: ClubsViewModel
    let community: CommunityHub
    let events: EventsViewModel
    let atitude: AtitudeViewModel
    let admin: AdminViewModel
    let adminContent: AdminContentViewModel
    let adminBusiness: AdminBusinessViewModel
    let notifications: NotificationsViewModel
    let loyalty: LoyaltyViewModel
    let promoClicks: PromoClickTracking
    let promoRedeemer: PromoRedeeming
    var selectedTab: AppTab
    /// Categoria que o Guia IA pediu para o Mapa filtrar (`[MAP:categoria|…]`). O mapa consome e zera.
    var pendingMapCategory: String?
    /// Sub-aba do +iTA pedida por um atalho da Home (`surf`, `delivery`, `marketplace`, `rides`…).
    var pendingPremiumTab: String?
    /// O microfone da Home abre o Guia IA já ouvindo. O Guia consome e zera.
    var pendingGuideVoice = false
    let shortcuts: HomeShortcutsStore
    /// Tela em que o login abre (vazio = login; `.register` quando vem das boas-vindas).
    var loginPath: [AuthDestination] = []
    /// Folha de login aberta (disparada por telas que exigem conta).
    var isPresentingLogin = false

    init(
        supabase: SupabaseClient,
        auth: AuthServicing,
        session: SessionStore,
        merchants: MerchantRepository,
        location: LocationService,
        aiConsent: AIConsentStore? = nil,
        guideChat: GuideChatViewModel,
        guideSpeech: GuideSpeechOutput? = nil,
        home: HomeViewModel,
        profile: ProfileViewModel,
        surf: SurfViewModel,
        clubs: ClubsViewModel,
        community: CommunityHub,
        events: EventsViewModel? = nil,
        atitude: AtitudeViewModel? = nil,
        admin: AdminViewModel? = nil,
        adminContent: AdminContentViewModel? = nil,
        adminBusiness: AdminBusinessViewModel? = nil,
        notifications: NotificationsViewModel? = nil,
        loyalty: LoyaltyViewModel? = nil,
        promoClicks: PromoClickTracking = NoopPromoClickTracker(),
        promoRedeemer: PromoRedeeming = UnavailablePromoRedeemer(),
        shortcuts: HomeShortcutsStore? = nil,
        selectedTab: AppTab = .home
    ) {
        self.shortcuts = shortcuts ?? HomeShortcutsStore()
        self.supabase = supabase
        self.auth = auth
        self.session = session
        self.merchants = merchants
        self.location = location
        self.aiConsent = aiConsent ?? AIConsentStore()
        self.guideChat = guideChat
        self.guideSpeech = guideSpeech ?? GuideSpeechOutput()
        self.home = home
        self.profile = profile
        self.surf = surf
        self.clubs = clubs
        self.community = community
        self.admin = admin ?? AdminViewModel(repository: SupabaseAdminRepository(client: supabase))
        self.adminContent = adminContent ?? AdminContentViewModel(repository: SupabaseAdminContentRepository(client: supabase))
        self.adminBusiness = adminBusiness ?? AdminBusinessViewModel(repository: SupabaseAdminBusinessRepository(client: supabase))
        self.loyalty = loyalty ?? LoyaltyViewModel(repository: SupabaseLoyaltyRepository(client: supabase))
        self.notifications = notifications ?? NotificationsViewModel(repository: SupabaseNotificationRepository(
            client: supabase, salve: SupabaseSalveRepository(client: supabase), moderation: SupabaseModerationRepository(client: supabase)))
        self.atitude = atitude ?? AtitudeViewModel(repository: SupabaseAtitudeRepository(client: supabase))
        self.events = events ?? EventsViewModel(repository: SupabaseEventRepository(client: supabase), xp: SupabaseXPService(client: supabase))
        self.promoClicks = promoClicks
        self.promoRedeemer = promoRedeemer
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
        let weather = OpenMeteoWeatherService()
        let guideChat = GuideChatViewModel(
            llm: SupabaseGuideLLMService(),
            context: GuideContextBuilder(client: client, weather: weather)
        )
        let merchants = SupabaseMerchantRepository(client: client)
        let home = HomeViewModel(content: SupabaseHomeRepository(client: client), merchants: merchants, weather: weather)
        return AppEnvironment(
            supabase: client,
            auth: SupabaseAuthService(client: client),
            session: session,
            merchants: merchants,
            location: LocationService(),
            guideChat: guideChat,
            home: home,
            profile: ProfileViewModel(repository: SupabaseProfileRepository(client: client)),
            surf: SurfViewModel(service: OpenMeteoSurfService()),
            clubs: ClubsViewModel(repository: SupabaseClubRepository(client: client),
                                  moderation: SupabaseModerationRepository(client: client),
                                  xp: SupabaseXPService(client: client)),
            community: CommunityHub.live(client: client),
            selectedTab: DebugLaunch.initialTab ?? .home
        )
    }

    /// Atualiza o sino (só com conta). Chamado ao abrir o app, a cada minuto e ao puxar o painel.
    func refreshNotifications() async {
        guard let id = session.userID else { notifications.reset(); return }
        await notifications.refresh(userID: id.uuidString, isAdmin: session.userType == "admin")
    }

    /// Leva ao destino de um aviso (aba e, no +iTA, sub-aba).
    func open(_ destination: NotificationDestination) {
        pendingPremiumTab = destination.premiumSection
        selectedTab = destination.tab
    }

    /// Pede login quando a ação exige conta. Retorna `true` se já está logado.
    @discardableResult
    func requireAccount() -> Bool {
        if session.state == .signedIn { return true }
        isPresentingLogin = true
        return false
    }
}
