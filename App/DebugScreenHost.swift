#if DEBUG
import CoreLocation
import SwiftUI

/// Renderiza uma tela isolada em um estado fixo, para os prints automáticos do CI.
struct DebugScreenHost: View {
    @Environment(AppEnvironment.self) private var environment
    let screen: DebugLaunch.Screen

    var body: some View {
        switch screen {
        case .login:
            LoginView(model: LoginViewModel(auth: environment.auth))
        case .loginPhone:
            LoginView(model: loginModel { $0.select(.phone); $0.phone = "73999999999" })
        case .loginCode:
            LoginView(model: loginModel { $0.select(.phone); $0.phone = "73999999999"; $0.step = .phoneCode })
        case .register:
            authStack { RegisterView(model: RegisterViewModel(auth: environment.auth)) }
        case .registerCode:
            authStack {
                RegisterView(model: registerModel { $0.email = "voce@email.com"; $0.step = .emailCode })
            }
        case .forgotPassword:
            authStack { ForgotPasswordView(auth: environment.auth) }
        case .onboardingPremium, .onboardingFree:
            OnboardingView()
        case .profileSignedOut, .profileSignedIn:
            NavigationStack { ProfileView() }
        case .mapPins:
            NavigationStack { MapScreen(model: MapViewModel(repository: SampleMerchantRepository())) }
        case .mapDetail:
            NavigationStack {
                MapScreen(model: MapViewModel(repository: SampleMerchantRepository(),
                                              preselectID: SampleMerchants.preselectID))
            }
        case .mapList:
            NavigationStack {
                MapScreen(model: MapViewModel(repository: SampleMerchantRepository(), mode: .list))
            }
        case .guideConsent:
            NavigationStack { AIConsentView() }
        case .guideChat:
            NavigationStack { GuideView(model: GuideChatViewModel.sample()) }
        case .guideChatLoading:
            NavigationStack { GuideView(model: GuideChatViewModel.sample(loading: true)) }
        case .homeSample:
            withTabBar { HomeView(model: sampleHome(empty: false)) }
        case .homeSampleBottom:
            withTabBar { HomeView(model: sampleHome(empty: false), startsAtBottom: true) }
        case .homeAd:
            withTabBar { HomeView(model: sampleHome(empty: false, hasTopAd: true)) }
        case .homeShortcuts:
            HomeShortcutsSheet(store: environment.shortcuts)
        case .welcome:
            WelcomeView { _ in }
        case .welcomeBenefits:
            WelcomeView(step: .benefits) { _ in }
        case .welcomeImpact:
            WelcomeView(step: .impact) { _ in }
        case .profileDashboard:
            NavigationStack { ProfileView(injectedModel: ProfileViewModel.sample()) }
        case .profileDashboardBottom:
            NavigationStack { ProfileView(injectedModel: ProfileViewModel.sample(), startsAtBottom: true) }
        case .premiumSurf:
            NavigationStack { PremiumView(injectedSurf: SurfViewModel.sample()) }
        case .premiumSurfBottom:
            NavigationStack { PremiumView(injectedSurf: SurfViewModel.sample(), surfStartsAtBottom: true) }
        case .premiumDelivery:
            NavigationStack { PremiumView(initial: .delivery, injectedCommunity: CommunityHub.sample(delivery: .formSample())) }
        case .deliveryActive:
            NavigationStack { PremiumView(initial: .delivery, injectedCommunity: CommunityHub.sample(delivery: .activeSample())) }
        case .premiumLocked:
            NavigationStack { PremiumView() }
        case .premiumClubs:
            NavigationStack { PremiumView(initial: .clubs, injectedClubs: ClubsViewModel.sample()) }
        case .clubInfoPaid:
            NavigationStack { DebugClubDetail(clubID: "c2", tab: .info) }
        case .clubChat:
            NavigationStack { DebugClubDetail(clubID: "c1", tab: .chat) }
        case .premiumServices:
            NavigationStack { PremiumView(initial: .services, injectedCommunity: CommunityHub.sample()) }
        case .premiumRides:
            NavigationStack { PremiumView(initial: .rides, injectedCommunity: CommunityHub.sample()) }
        case .premiumMarket:
            NavigationStack { PremiumView(initial: .marketplace, injectedCommunity: CommunityHub.sample()) }
        case .premiumRentals:
            NavigationStack { PremiumView(initial: .rentals, injectedCommunity: CommunityHub.sample()) }
        case .premiumSalve:
            NavigationStack { PremiumView(initial: .salve, injectedCommunity: CommunityHub.sample()) }
        case .threadChat:
            NavigationStack {
                ThreadChatView(model: CommunityHub.sample().chat(
                    for: ChatRoute(kind: .service, threadID: "s1", ownerID: "u2", title: "Aulas de surf com Beto", allowsCompletion: true), userID: SampleClubRepository.me))
            }
        case .quizLevels:
            NavigationStack { QuizView() }
        case .eventsSample:
            EventsView(model: SampleNewScreens.eventsModel)
        case .eventDetail:
            NavigationStack { EventDetailView(model: SampleNewScreens.eventDetailModel) }
        case .atitudeSample:
            AtitudeView(model: SampleNewScreens.atitudeModel)
        case .atitudePoll:
            NavigationStack { AtitudeDetailView(model: SampleNewScreens.pollDetailModel) }
        case .atitudeLeague:
            NavigationStack { AtitudeDetailView(model: SampleNewScreens.leagueDetailModel) }
        case .adminSample:
            AdminView(model: SampleNewScreens.adminModel, events: SampleNewScreens.eventsModel, atitude: SampleNewScreens.atitudeModel, content: SampleNewScreens.adminContentModel, business: SampleNewScreens.adminBusinessModel)
        case .adminPlaces:
            NavigationStack { AdminPlacesView(model: SampleNewScreens.adminContentModel) }
        case .adminFidelity:
            NavigationStack { AdminFidelityView(content: SampleNewScreens.adminContentModel, model: SampleNewScreens.adminBusinessModel, initialPlace: AdminPlace(id: "m1", name: "Restaurante Mar Aberto", category: "restaurantes")) }
        case .adminReceipts:
            NavigationStack { AdminReceiptsView(model: SampleNewScreens.adminReceiptsModel) }
        case .loyalty:
            LoyaltyView(model: LoyaltyViewModel(repository: SampleLoyaltyRepository()))
        case .notificationsBell:
            NotificationsDebugHost(showPanel: false)
        case .notificationsPanel:
            NotificationsDebugHost(showPanel: true)
        case .adminClaims:
            NavigationStack { AdminClaimsView(model: SampleNewScreens.adminContentModel) }
        case .friendWeb:
            FriendWebView(model: FriendWebViewModel.sample(), meName: "Você", meAvatar: nil, meXP: 420)
        case .checkInSuccess:
            CheckInResultView(outcome: .success(merchant: SampleMerchants.all[0], xp: 50), onClose: {})
        case .checkInTooFar:
            CheckInResultView(outcome: .tooFar(merchant: SampleMerchants.all[0], meters: 1240), onClose: {})
        case .liveRides:
            DebugLiveRides()
        case .homeEmpty:
            withTabBar { HomeView(model: sampleHome(empty: true)) }
        }
    }

    /// Tela com a barra inferior do app, como o usuário vê.
    private func withTabBar<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0) {
            NavigationStack { content() }
            MainTabBar(selection: .constant(.home), isPremium: false)
        }
        .background(Color.night.ignoresSafeArea())
    }

    private func sampleHome(empty: Bool, hasTopAd: Bool = false) -> HomeViewModel {
        HomeViewModel(content: SampleHomeRepository(isEmpty: empty, hasTopAd: hasTopAd), merchants: SampleMerchantRepository(),
                      weather: SampleWeatherService())
    }

    private func loginModel(_ configure: (LoginViewModel) -> Void) -> LoginViewModel {
        let model = LoginViewModel(auth: environment.auth)
        configure(model)
        return model
    }

    private func registerModel(_ configure: (RegisterViewModel) -> Void) -> RegisterViewModel {
        let model = RegisterViewModel(auth: environment.auth)
        configure(model)
        return model
    }

    private func authStack<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        NavigationStack { content() }
            .tint(Color.brand)
    }
}

/// Abre um clube de exemplo já carregado (membro do c1, não membro dos demais).
private struct DebugClubDetail: View {
    let clubID: String
    let tab: ClubDetailViewModel.Tab
    @State private var model: ClubDetailViewModel?

    var body: some View {
        Group {
            if let model { ClubDetailView(model: model, initialTab: tab) } else { ProgressView() }
        }
        .task {
            let clubs = ClubsViewModel.sample()
            await clubs.load(userID: SampleClubRepository.me)
            if let club = clubs.clubs.first(where: { $0.id == clubID }) {
                let detail = clubs.detail(for: club, userID: SampleClubRepository.me)
                await detail.loadMessages()
                model = detail
            }
        }
    }
}
/// Mapa ao vivo com dados fictícios: passageiro a ~120 m de um motorista (mostra o aviso de 150 m).
private struct DebugLiveRides: View {
    @State private var model = CommunityHub.sample().liveRides

    var body: some View {
        LiveRidesView(model: model)
            .task {
                model.acceptConsent()
                await model.start(mode: .passenger, userID: SampleClubRepository.me, name: "Você")
                await model.locationUpdated(CLLocationCoordinate2D(latitude: -14.27795, longitude: -38.99560))
            }
    }
}
#endif
