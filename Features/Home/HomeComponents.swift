import SwiftUI

struct SectionHeader: View {
    let title: String
    let symbol: String
    var tint: Color = .brand
    var badge: String?

    var body: some View {
        HStack {
            Label {
                Text(title.uppercased()).font(.play(.subheadline, bold: true))
            } icon: {
                Image(systemName: symbol).foregroundStyle(tint)
            }
            Spacer()
            if let badge {
                Text(badge)
                    .font(.play(.caption2, bold: true))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(tint.opacity(0.18), in: Capsule())
                    .foregroundStyle(tint)
            }
        }
        .padding(.horizontal, 4)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Imagem remota com fallback (carregando ou falha), sempre preenchendo o quadro.
struct RemoteImage<Fallback: View>: View {
    let urlString: String?
    @ViewBuilder var fallback: () -> Fallback

    var body: some View {
        if let urlString, let url = URL(string: urlString) ?? URL(string: urlString.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "") {
            AsyncImage(url: url) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFill()
                } else {
                    fallback()
                }
            }
        } else {
            fallback()
        }
    }
}

/// Anúncio patrocinado do topo. Sem anúncio ativo a Home não mostra nada
/// (o convite "anuncie aqui" do web levaria a uma compra fora do app).
struct TopAdBanner: View {
    let promotion: Promotion
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            ZStack(alignment: .bottomLeading) {
                RemoteImage(urlString: promotion.imageURL) {
                    LinearGradient(colors: [Color(hex: 0x0A1428), Color(hex: 0x155E75)], startPoint: .topLeading, endPoint: .bottomTrailing)
                }
                LinearGradient(colors: [.clear, .black.opacity(0.78)], startPoint: .top, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 5) {
                    Label("PATROCINADO", systemImage: "sparkles")
                        .font(.play(.caption2, bold: true))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color.partnerGold, in: RoundedRectangle(cornerRadius: 6))
                        .foregroundStyle(.black)
                    Text(promotion.title).font(.play(.headline)).lineLimit(1)
                    if let description = promotion.description {
                        Text(description).font(.play(.footnote)).lineLimit(2).opacity(0.9)
                    }
                }
                .foregroundStyle(.white)
                .padding(16)
                .padding(.trailing, 44)
            }
            .frame(height: 150)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundStyle(.black)
                    .frame(width: 38, height: 38)
                    .background(Color.publicCyan, in: RoundedRectangle(cornerRadius: 12))
                    .padding(12)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Patrocinado: \(promotion.title)")
    }
}

/// Atalhos da Home: todas as seções do app, inclusive as que ainda não têm tela nativa
/// (aparecem com "Em breve" e passam a abrir assim que a tela existir; ver `isAvailable`).
/// Os do +iTA (`isRestricted`) têm cadeado para quem não é Premium.
struct QuickAction: Identifiable, Equatable {
    let id: String
    let title: String
    let symbol: String
    let colors: [Color]
    /// Sub-aba do +iTA que o atalho abre (ids iguais às abas do `Premium.jsx`). `nil` = tela própria, fora do +iTA.
    let premiumTab: String?
    /// Exige plano Premium (igual a `isRestricted` do `QuickActions.jsx`).
    let isRestricted: Bool
    /// `false` enquanto a tela nativa não existe: o atalho aparece, mas mostra "Em breve".
    let isAvailable: Bool

    private init(_ id: String, _ title: String, _ symbol: String, _ colors: [UInt32], premiumTab: String? = nil,
                 restricted: Bool = true, available: Bool? = nil) {
        self.id = id
        self.title = title
        self.symbol = symbol
        self.colors = colors.map { Color(hex: $0) }
        self.premiumTab = premiumTab
        self.isRestricted = restricted
        // Atalhos do +iTA já levam à aba +iTA; os demais só abrem quando a tela própria for criada.
        self.isAvailable = available ?? (premiumTab != nil)
    }

    static let surf = QuickAction("surf", "Surf", "water.waves", [0x2563EB, 0x06B6D4], premiumTab: "surf")

    /// Ordem do web (`QuickActions.jsx`) + as demais sub-abas do +iTA (Serviços, Clubes, Salve!, BnB).
    static let all: [QuickAction] = [
        QuickAction("atitude", "Atitude Positiva", "peacesign", [0x10B981, 0x34D399], restricted: false, available: true),
        QuickAction("events", "Eventos", "calendar", [0x0EA5E9, 0x38BDF8], restricted: false, available: true),
        QuickAction("games", "Quiz", "questionmark.bubble.fill", [0xF59E0B, 0xFBBF24], restricted: false, available: true),
        QuickAction("loyalty", "Fidelidade", "giftcard.fill", [0xD97706, 0xF59E0B], restricted: false, available: true),
        surf,
        QuickAction("delivery", "Delivery", "fork.knife", [0xEF4444, 0xF87171], premiumTab: "delivery"),
        QuickAction("marketplace", "Mercado", "bag.fill", [0x14B8A6, 0x2DD4BF], premiumTab: "marketplace"),
        QuickAction("rides", "Caronas", "car.fill", [0x3B82F6, 0x60A5FA], premiumTab: "rides"),
        QuickAction("community", "@+iTAgram", "camera.fill", [0xEC4899, 0xF472B6]),
        QuickAction("services", "Serviços", "wrench.and.screwdriver.fill", [0x8B5CF6, 0xA78BFA], premiumTab: "services"),
        QuickAction("clubs", "Clubes", "crown.fill", [0xD97706, 0xFBBF24], premiumTab: "clubs"),
        QuickAction("salve", "Salve!", "light.beacon.max.fill", [0xDC2626, 0xF87171], premiumTab: "salve"),
        QuickAction("rentals", "BnB", "house.fill", [0x0D9488, 0x5EEAD4], premiumTab: "rentals"),
    ]
}

/// Grade de atalhos (4 por linha, quebra em várias linhas).
struct QuickActionsGrid: View {
    let actions: [QuickAction]
    let isPremium: Bool
    let onTap: (QuickAction) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: 4)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 14) {
            ForEach(actions) { action in
                Button { onTap(action) } label: { tile(action) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(label(for: action))
            }
        }
    }

    private func label(for action: QuickAction) -> String {
        if !action.isAvailable { return "\(action.title), em breve" }
        return action.isRestricted && !isPremium ? "\(action.title), exclusivo Premium" : action.title
    }

    private func tile(_ action: QuickAction) -> some View {
        VStack(spacing: 6) {
            Image(systemName: action.symbol)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 56, height: 56)
                .background(LinearGradient(colors: action.colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .opacity(action.isAvailable ? 1 : 0.55)
                .overlay(alignment: .topTrailing) {
                    if action.isRestricted && !isPremium && action.isAvailable {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(Color.partnerGold)
                            .padding(4)
                            .background(Color(hex: 0x050B14), in: Circle())
                            .offset(x: 4, y: -4)
                    }
                }
                .overlay(alignment: .bottom) {
                    if !action.isAvailable {
                        Text("Em breve")
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Color(hex: 0x050B14), in: Capsule())
                            .foregroundStyle(.white)
                            .offset(y: 6)
                    }
                }
            Text(action.title)
                .font(.play(.caption, bold: true))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
    }
}

/// "Parceiros em destaque": carrossel horizontal; tocar abre o mesmo detalhe do Mapa.
struct PartnersSection: View {
    let partners: [Merchant]
    let onTap: (Merchant) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Parceiros em destaque", symbol: "crown.fill", tint: .partnerGold, badge: "Premium")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(partners) { partner in
                        Button { onTap(partner) } label: { card(partner) }.buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 2)
            }
            .scrollClipDisabled()
        }
    }

    private func card(_ partner: Merchant) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            MerchantLogo(merchant: partner, emojiSize: 34)
                .frame(width: 148, height: 96)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(alignment: .topLeading) {
                    Text("PARCEIRO")
                        .font(.play(.caption2, bold: true))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Color(hex: 0x050B14, opacity: 0.9), in: RoundedRectangle(cornerRadius: 5))
                        .foregroundStyle(Color.publicCyan)
                        .padding(6)
                }
            Text(partner.name).font(.play(.subheadline, bold: true)).lineLimit(1)
            Text((partner.category ?? "Comércio").uppercased())
                .font(.play(.caption2, bold: true)).foregroundStyle(Color.publicCyan).lineLimit(1)
            Label(partner.address.map { String($0.split(separator: "-").first ?? "Itacaré").trimmingCharacters(in: .whitespaces) } ?? "Itacaré",
                  systemImage: "mappin.circle.fill")
                .font(.play(.caption2)).foregroundStyle(.secondary).lineLimit(1)
        }
        .padding(10)
        .frame(width: 168, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Contagem regressiva ao vivo (1 atualização por segundo).
struct CountdownText: View {
    let until: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Text(Promotion.countdownText(until: until, now: context.date))
                .font(.system(.caption, design: .monospaced, weight: .bold))
                .monospacedDigit()
        }
    }
}

/// "Promoções ativas": alertas urgentes (faixa amarela com contagem regressiva) + ofertas em cartões.
struct ActivePromotionsSection: View {
    let promotions: [Promotion]
    let onTap: (Promotion) -> Void

    var body: some View {
        let urgent = promotions.filter(\.isUrgentAlert)
        let normal = promotions.filter { !$0.isUrgentAlert }
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Promoções ativas", symbol: "percent", tint: .brand)
            ForEach(urgent) { promo in
                Button { onTap(promo) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "bell.badge.fill").foregroundStyle(Color.partnerGold)
                            .frame(width: 32, height: 32)
                            .background(Color.partnerGold.opacity(0.2), in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(promo.title.uppercased()).font(.play(.footnote, bold: true)).lineLimit(1)
                            if let description = promo.description {
                                Text(description).font(.play(.caption)).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        Spacer(minLength: 6)
                        if let end = promo.expirationDate {
                            Label { CountdownText(until: end) } icon: { Image(systemName: "clock") }
                                .font(.play(.caption2, bold: true))
                                .padding(.horizontal, 8).padding(.vertical, 5)
                                .background(Color.partnerGold.opacity(0.15), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                    .foregroundStyle(Color(hex: 0xB45309))
                    .padding(12)
                    .background(Color.partnerGold.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.partnerGold.opacity(0.35)))
                }
                .buttonStyle(.plain)
            }
            if !normal.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(normal) { promo in
                            Button { onTap(promo) } label: { card(promo) }.buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 2)
                }
                .scrollClipDisabled()
            }
        }
    }

    private func card(_ promo: Promotion) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            RemoteImage(urlString: promo.imageURL) {
                Text("🏷️").font(.system(size: 34)).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.brand.opacity(0.15))
            }
            .frame(width: 176, height: 92)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            Text(promo.title).font(.play(.subheadline, bold: true)).lineLimit(2)
            Text("De: \(promo.merchantName ?? "Estabelecimento")").font(.play(.caption)).foregroundStyle(.secondary).lineLimit(1)
            Spacer(minLength: 0)
            HStack {
                if promo.couponCode != nil || promo.discountValue != nil {
                    Label(promo.discountValue ?? "Cupom", systemImage: "ticket.fill")
                        .font(.play(.caption2, bold: true))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Color.brand.opacity(0.15), in: RoundedRectangle(cornerRadius: 5))
                        .foregroundStyle(Color.brand)
                } else {
                    Text("Oferta local").font(.play(.caption2, bold: true)).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "arrow.right").font(.caption).foregroundStyle(Color.brand)
            }
        }
        .padding(10)
        .frame(width: 196, height: 196, alignment: .topLeading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// "Alertas de desconto": cartões laranja com o fim da oferta. (O "Pagamento rápido" do web, hoje só
/// simulado, não existe aqui; ver `PromoRedeeming` para ligar um fluxo real depois.)
struct DiscountAlertsSection: View {
    let alerts: [Promotion]
    let onTap: (Promotion) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Alertas de desconto", symbol: "tag.fill", tint: .partnerGold,
                          badge: "\(alerts.count) ativa\(alerts.count > 1 ? "s" : "")")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(alerts) { alert in
                        Button { onTap(alert) } label: { card(alert) }.buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 2)
            }
            .scrollClipDisabled()
        }
    }

    private func card(_ alert: Promotion) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(alert.title).font(.play(.subheadline, bold: true)).lineLimit(2)
            Label((alert.merchantName ?? "Comércio").uppercased(), systemImage: "storefront.fill")
                .font(.play(.caption2, bold: true))
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(.black.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
            if let description = alert.description {
                Text(description).font(.play(.footnote)).opacity(0.85).lineLimit(2)
            }
            Spacer(minLength: 0)
            if let end = alert.endTime {
                Label("Encerra \(Promotion.relativeEndText(end))", systemImage: "clock")
                    .font(.play(.caption2, bold: true)).opacity(0.75)
            }
        }
        .foregroundStyle(Color(hex: 0x050B14))
        .padding(14)
        .frame(width: 252, height: 148, alignment: .topLeading)
        .background(LinearGradient(colors: [Color(hex: 0xF59E0B), Color(hex: 0xF97316)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// "Últimas notícias" com filtro por categoria.
struct NewsSection: View {
    let state: SectionState<[NewsArticle]>
    let selected: NewsCategory
    let onSelect: (NewsCategory) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Últimas notícias", symbol: "newspaper.fill", tint: .brand)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(NewsCategory.allCases) { category in
                        Button { onSelect(category) } label: {
                            Label(category.label, systemImage: category.symbol)
                                .font(.play(.footnote, bold: true))
                                .padding(.horizontal, 14)
                                .frame(minHeight: 40)
                                .background(selected == category ? Color.brand : Color(.secondarySystemBackground), in: Capsule())
                                .foregroundStyle(selected == category ? .white : .primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 2)
            }
            .scrollClipDisabled()

            switch state {
            case .loading:
                ProgressView().frame(maxWidth: .infinity, minHeight: 80)
            case .failed:
                placeholder("Não foi possível carregar as notícias.")
            case let .loaded(articles):
                if articles.isEmpty {
                    placeholder("Nenhuma notícia disponível")
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(articles) { card($0) }
                        }
                        .padding(.horizontal, 2)
                    }
                    .scrollClipDisabled()
                }
            }
        }
    }

    private func placeholder(_ text: String) -> some View {
        Text(text).font(.play(.footnote)).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, minHeight: 70)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func card(_ article: NewsArticle) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            RemoteImage(urlString: article.imageURL) { Color(.tertiarySystemFill) }
                .frame(width: 236, height: 100)
                .clipped()
                .overlay(alignment: .topLeading) {
                    if let category = article.category {
                        Text(category.capitalized)
                            .font(.play(.caption2, bold: true))
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Self.color(for: category), in: RoundedRectangle(cornerRadius: 5))
                            .foregroundStyle(.white)
                            .padding(8)
                    }
                }
            VStack(alignment: .leading, spacing: 4) {
                Text(article.title).font(.play(.subheadline, bold: true)).lineLimit(2)
                if let summary = article.summary {
                    Text(summary).font(.play(.caption)).foregroundStyle(.secondary).lineLimit(2)
                }
                if let date = article.createdAt {
                    Text(date.formatted(Date.RelativeFormatStyle(presentation: .named, unitsStyle: .wide, locale: Locale(identifier: "pt_BR"))))
                        .font(.play(.caption2)).foregroundStyle(.tertiary)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(width: 236, height: 108, alignment: .topLeading)
        }
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    static func color(for category: String) -> Color {
        switch category.lowercased() {
        case "policial": Color(hex: 0xEF4444)
        case "esportes": Color(hex: 0x22C55E)
        case "eventos": Color(hex: 0x10B981)
        case "historias": Color(hex: 0x3B82F6)
        default: Color(hex: 0x475569)
        }
    }
}

/// "Na agenda": próximos eventos.
struct EventsSection: View {
    let events: [CityEvent]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Na agenda", symbol: "calendar", tint: .publicCyan)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(events) { card($0) }
                }
                .padding(.horizontal, 2)
            }
            .scrollClipDisabled()
        }
    }

    private func card(_ event: CityEvent) -> some View {
        ZStack(alignment: .bottomLeading) {
            RemoteImage(urlString: event.imageURL) {
                LinearGradient(colors: [Color(hex: 0x155E75), Color(hex: 0x0A1428)], startPoint: .top, endPoint: .bottom)
            }
            LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 5) {
                Text((event.category ?? "Evento").uppercased())
                    .font(.play(.caption2, bold: true))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Color.brandSecondary.opacity(0.6), in: RoundedRectangle(cornerRadius: 5))
                Text(event.title).font(.play(.subheadline, bold: true)).lineLimit(2)
                if let location = event.location {
                    Label(location, systemImage: "mappin.circle.fill").font(.play(.caption)).lineLimit(1)
                }
            }
            .foregroundStyle(.white)
            .padding(14)
        }
        .frame(width: 204, height: 236)
        .overlay(alignment: .topTrailing) {
            if let badge = event.badge {
                VStack(spacing: 1) {
                    Text(badge.month.uppercased()).font(.play(.caption2, bold: true)).foregroundStyle(Color.publicCyan)
                    Text(badge.day).font(.play(.headline))
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
                .environment(\.colorScheme, .dark)
                .padding(10)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
