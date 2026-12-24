import SwiftUI

/// Início (+iTACARÉ), na ordem do `Home.jsx`: Guia IA, tempo e mar, anúncio ou parceiro, atalhos, promoções,
/// parceiros, agenda, notícias e alertas de desconto. Cada seção carrega de forma independente.
struct HomeView: View {
    @Environment(AppEnvironment.self) private var environment
    @Bindable var model: HomeViewModel
    /// Só para os prints do CI: abre rolado até o fim, para fotografar notícias e alertas.
    var startsAtBottom = false

    @State private var promoDetail: Promotion?
    @State private var merchantDetail: Merchant?
    @State private var comingSoon: QuickAction?
    @State private var standalone: StandaloneScreen?

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                GuideBar(onOpen: { environment.selectedTab = .guide }, onVoice: {
                    environment.pendingGuideVoice = true
                    environment.selectedTab = .guide
                })

                Button { environment.selectedTab = .map } label: {
                    WeatherCardView(conditions: model.conditions, isLoading: model.isLoadingConditions)
                }
                .buttonStyle(.plain)

                topBanner

                QuickActionsGrid(actions: environment.shortcuts.actions, isPremium: environment.session.isPremium, onTap: openQuickAction)

                if let promotions = model.promotions.value, !promotions.isEmpty {
                    ActivePromotionsSection(promotions: promotions, onSeeAll: { environment.selectedTab = .premium }) { open($0) }
                }

                if let partners = model.partners.value, !partners.isEmpty {
                    PartnersSection(partners: partners) { merchantDetail = $0 }
                }

                if let events = model.events.value, !events.isEmpty {
                    EventsSection(events: events) { standalone = .events }
                }

                NewsSection(state: model.news, selected: model.newsCategory) { category in
                    Task { await model.selectNewsCategory(category) }
                }

                if let alerts = model.discountAlerts.value, !alerts.isEmpty {
                    DiscountAlertsSection(alerts: alerts) { open($0) }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 40)
        }
        .defaultScrollAnchor(startsAtBottom ? .bottom : .top)
        .safeAreaInset(edge: .top, spacing: 0) { HomeTopBar() }
        .background { lighthouse }
        .toolbar(.hidden, for: .navigationBar)
        .task { await model.load() }
        .refreshable { await model.load() }
        .sheet(item: $promoDetail) { PromoDetailSheet(promotion: $0) }
        .fullScreenCover(item: $standalone) { StandaloneContainer(screen: $0) }
        .alert(comingSoon?.title ?? "", isPresented: Binding(get: { comingSoon != nil }, set: { if !$0 { comingSoon = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Essa seção ainda está sendo criada no app do iPhone. Em breve ela aparece aqui!")
        }
        .sheet(item: $merchantDetail) { merchant in
            MerchantDetailSheet(
                merchant: merchant,
                distanceText: merchant.distance(from: environment.location.location).map { DistanceFormatter.text(meters: $0) },
                onRequestLogin: {
                    merchantDetail = nil
                    Task {
                        try? await Task.sleep(for: .milliseconds(450))
                        environment.isPresentingLogin = true
                    }
                }
            )
        }
    }

    /// Anúncio do topo; sem anúncio ativo, os parceiros se revezam.
    @ViewBuilder
    private var topBanner: some View {
        switch model.topAd {
        case .loading: EmptyView()
        case let .loaded(.some(ad)): TopAdBanner(promotion: ad) { open(ad, countsClick: true) }
        case .loaded(.none), .failed: PartnerSpotlight(partners: model.spotlight) { merchantDetail = $0 }
        }
    }

    /// Farol de Itacaré fixo ao fundo, escurecendo até o navy.
    private var lighthouse: some View {
        Color.night
            .overlay { Image("Lighthouse").resizable().scaledToFill() }
            .overlay(LinearGradient(colors: [Color.night.opacity(0.6), Color.night.opacity(0.8), Color.night], startPoint: .top, endPoint: .bottom))
            .clipped()
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }

    private func open(_ promotion: Promotion, countsClick: Bool = false) {
        promoDetail = promotion
        if countsClick {
            let tracker = environment.promoClicks
            Task { await tracker.trackClick(promotionID: promotion.id) }
        }
    }

    /// Atalhos do +iTA: Premium abre a sub-aba; quem não é Premium cai no +iTA (ou no login, se visitante).
    private func openQuickAction(_ action: QuickAction) {
        guard action.isAvailable else {
            comingSoon = action
            return
        }
        if let screen = StandaloneScreen(actionID: action.id) {
            if screen == .loyalty && environment.session.state != .signedIn { environment.isPresentingLogin = true; return }
            standalone = screen
            return
        }
        if action.isRestricted && !environment.session.isPremium {
            // Visitante entra; logado sem plano vai para a aba +iTA (onde o Premium é oferecido).
            if environment.session.state == .signedIn { environment.selectedTab = .premium } else { environment.isPresentingLogin = true }
            return
        }
        if let tab = action.premiumTab { environment.pendingPremiumTab = tab }
        environment.selectedTab = .premium
    }
}
