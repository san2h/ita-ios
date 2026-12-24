import SwiftUI

/// Sub-abas do +iTA (ids iguais às abas do `Premium.jsx` e aos `premiumTab` dos atalhos da Home).
enum PremiumSection: String, CaseIterable, Identifiable {
    case marketplace, rides, delivery, services, clubs, surf, salve, rentals

    var id: String { rawValue }

    var title: String {
        switch self {
        case .marketplace: "Mercado"
        case .rides: "Caronas"
        case .delivery: "Delivery"
        case .services: "Serviços"
        case .clubs: "Clubes"
        case .surf: "Surf"
        case .salve: "Salve!"
        case .rentals: "BnB"
        }
    }

    var symbol: String {
        switch self {
        case .marketplace: "bag.fill"
        case .rides: "car.fill"
        case .delivery: "fork.knife"
        case .services: "wrench.and.screwdriver.fill"
        case .clubs: "crown.fill"
        case .surf: "water.waves"
        case .salve: "light.beacon.max.fill"
        case .rentals: "house.fill"
        }
    }

    /// Seções com tela nativa. As demais mostram "Em breve" (as telas entram uma a uma).
    var isAvailable: Bool { true }
}

/// Aba +iTA: exige login e plano Premium; troca de sub-aba por chips e recebe o atalho vindo da Home.
struct PremiumView: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var selected: PremiumSection

    /// Injetáveis para os prints do CI.
    var injectedSurf: SurfViewModel?
    var injectedClubs: ClubsViewModel?
    var injectedCommunity: CommunityHub?
    var surfStartsAtBottom = false

    init(initial: PremiumSection = .surf, injectedSurf: SurfViewModel? = nil, injectedClubs: ClubsViewModel? = nil,
         injectedCommunity: CommunityHub? = nil, surfStartsAtBottom: Bool = false) {
        _selected = State(initialValue: initial)
        self.injectedSurf = injectedSurf
        self.injectedClubs = injectedClubs
        self.injectedCommunity = injectedCommunity
        self.surfStartsAtBottom = surfStartsAtBottom
    }

    private var session: SessionStore { environment.session }

    var body: some View {
        Group {
            switch session.state {
            case .loading:
                ProgressView()
            case .signedOut:
                ContentUnavailableView {
                    Label("+iTA Premium", systemImage: "crown")
                        .font(.play(.title2, bold: true))
                } description: {
                    Text("Entre na sua conta para ver o que é exclusivo da comunidade de Itacaré.").font(.play(.body))
                } actions: {
                    Button("Entrar ou criar conta") { environment.isPresentingLogin = true }
                        .buttonStyle(.brandPrimary).fixedSize()
                }
            case .signedIn:
                if session.isPremium { content } else { locked }
            }
        }
        .nightBackground()
        .navigationTitle("+iTA")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: consumePendingTab)
        .onChange(of: environment.pendingPremiumTab) { _, _ in consumePendingTab() }
    }

    private var content: some View {
        VStack(spacing: 8) {
            sectionChips
            switch selected {
            case .surf:
                SurfView(model: injectedSurf ?? environment.surf, startsAtBottom: surfStartsAtBottom)
            case .clubs:
                ClubsView(model: injectedClubs ?? environment.clubs)
            case .services:
                ServicesView(model: (injectedCommunity ?? environment.community).services)
            case .rides:
                RidesView(model: (injectedCommunity ?? environment.community).rides)
            case .marketplace:
                MarketView(model: (injectedCommunity ?? environment.community).market)
            case .rentals:
                RentalsView(model: (injectedCommunity ?? environment.community).rentals)
            case .salve:
                SalveView(model: (injectedCommunity ?? environment.community).salve)
            case .delivery:
                DeliveryView(model: (injectedCommunity ?? environment.community).delivery)
            default:
                FeatureSoonView(section: selected)
            }
        }
    }

    private var sectionChips: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(PremiumSection.allCases) { section in
                        Button { selected = section } label: {
                            Label(section.title, systemImage: section.symbol)
                                .font(.play(.footnote, bold: true))
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .foregroundStyle(section == selected ? Color.white : Color.primary)
                                .background(section == selected ? Color.brand : Color.surface, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(section == selected ? .isSelected : [])
                        .id(section)
                    }
                }
                .padding(.horizontal, 16)
            }
            .onAppear { proxy.scrollTo(selected, anchor: .center) }
            .onChange(of: selected) { _, section in
                withAnimation { proxy.scrollTo(section, anchor: .center) }
            }
        }
        .padding(.top, 8)
    }

    /// Conta gratuita: explica o plano. Se a assinatura (StoreKit 2) for adotada, entra aqui no lugar do aviso.
    private var locked: some View {
        ContentUnavailableView {
            Label("Exclusivo Premium", systemImage: "lock.fill")
                .font(.play(.title2, bold: true))
        } description: {
            VStack(spacing: 6) {
                Text("Surf, Mercado, Caronas, Delivery, Serviços, Clubes, Salve! e BnB são recursos das contas +iTA Premium.")
                    .font(.play(.body))
                Text("Conta: \(session.email ?? session.phone ?? "—") · tipo: \(session.userType ?? "—")")
                    .font(.play(.caption)).foregroundStyle(.secondary).textSelection(.enabled)
                if let error = session.profileError {
                    Text("Não consegui ler o seu perfil: \(error)").font(.play(.caption)).foregroundStyle(.red).textSelection(.enabled)
                }
            }
        } actions: {
            Button("Atualizar minha conta") { Task { await environment.session.refreshProfile() } }
        }
    }

    private func consumePendingTab() {
        guard let raw = environment.pendingPremiumTab else { return }
        if let section = PremiumSection(rawValue: raw) { selected = section }
        environment.pendingPremiumTab = nil
    }
}

/// Seção ainda sem tela nativa.
struct FeatureSoonView: View {
    let section: PremiumSection

    var body: some View {
        ContentUnavailableView {
            Label(section.title, systemImage: section.symbol)
                .font(.play(.title2, bold: true))
        } description: {
            Text("Essa seção está sendo criada no app do iPhone e chega nas próximas atualizações.")
                .font(.play(.body))
        } actions: {
            Text("Em breve")
                .font(.play(.footnote, bold: true))
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(Color.brand.opacity(0.15), in: Capsule())
                .foregroundStyle(Color.brand)
        }
    }
}
