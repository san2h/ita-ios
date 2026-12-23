import SwiftUI

/// Início (+iTACARÉ): surf e clima, anúncio, atalhos, parceiros, promoções, notícias e agenda.
/// As seções seguem a ordem do `Home.jsx` do web e carregam de forma independente.
struct HomeView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var model: HomeViewModel
    /// Só para os prints do CI: abre rolado até o fim, para fotografar notícias e agenda.
    var startsAtBottom = false

    @State private var promoDetail: Promotion?
    @State private var merchantDetail: Merchant?
    @State private var comingSoon: QuickAction?
    @State private var standalone: StandaloneScreen?

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                if case let .loaded(ad?) = model.topAd {
                    TopAdBanner(promotion: ad) { open(ad, countsClick: true) }
                }

                Button { openQuickAction(QuickAction.surf) } label: {
                    WeatherCardView(conditions: model.conditions, isLoading: model.isLoadingConditions)
                }
                .buttonStyle(.plain)

                if let alerts = model.discountAlerts.value, !alerts.isEmpty {
                    DiscountAlertsSection(alerts: alerts) { open($0) }
                }

                QuickActionsGrid(actions: QuickAction.all.filter(\.isAvailable), isPremium: environment.session.isPremium, onTap: openQuickAction)

                if let partners = model.partners.value, !partners.isEmpty {
                    PartnersSection(partners: partners) { merchantDetail = $0 }
                }

                if let promotions = model.promotions.value, !promotions.isEmpty {
                    ActivePromotionsSection(promotions: promotions) { open($0) }
                }

                NewsSection(state: model.news, selected: model.newsCategory) { category in
                    Task { await model.selectNewsCategory(category) }
                }

                if let events = model.events.value, !events.isEmpty {
                    EventsSection(events: events)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .defaultScrollAnchor(startsAtBottom ? .bottom : .top)
        .background(alignment: .top) { lighthouse }
        .navigationTitle("+iTACARÉ")
        .navigationBarTitleDisplayMode(.inline)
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

    /// Farol de Itacaré ao fundo, bem suave (só no modo escuro, como o fundo escuro do web).
    @ViewBuilder
    private var lighthouse: some View {
        if colorScheme == .dark {
            Image("Lighthouse")
                .resizable()
                .scaledToFill()
                .frame(height: 360)
                .clipped()
                .opacity(0.22)
                .mask(LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom))
                .ignoresSafeArea()
                .accessibilityHidden(true)
        }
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
