import SwiftUI

/// Título de seção da Home (caixa-alta, ícone colorido), com botão ou selo à direita.
struct SectionHeader: View {
    enum Trailing {
        case badge(String)
        case action(String, () -> Void)
    }

    let title: String
    var icon: String?
    var tint: Color = Color(hex: 0x34D399)
    var trailing: Trailing?

    var body: some View {
        HStack(spacing: 8) {
            if let icon { AppIcon(icon, size: 20).foregroundStyle(tint) } else { Image("PartnerSeal").resizable().scaledToFit().frame(height: 30).accessibilityHidden(true) }
            Text(title.uppercased())
                .font(.play(.subheadline, bold: true)).foregroundStyle(.white)
                .lineLimit(1).minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 6)
            switch trailing {
            case let .badge(text): pill(text)
            case let .action(text, run): Button(action: run) { pill(text).frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.plain)
            case nil: EmptyView()
            }
        }
        .padding(.horizontal, 4)
        .frame(minHeight: 44)
    }

    private func pill(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.play(.caption2, bold: true))
            .foregroundStyle(Color.cyanSoft)
            .padding(.horizontal, 12)
            .frame(minHeight: 26)
            .background(Color(hex: 0x1E3A8A, opacity: 0.6), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color(hex: 0x1D4ED8, opacity: 0.5)))
    }
}

/// Fundo dos cartões da Home: navy com contorno azul.
private struct HomeCard: ViewModifier {
    var radius: CGFloat = 24

    func body(content: Content) -> some View {
        content
            .background(Color.surface.opacity(0.96))
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Color.surfaceLine))
    }
}

private extension View {
    func homeCard(radius: CGFloat = 24) -> some View { modifier(HomeCard(radius: radius)) }
}

/// Faixa horizontal que sangra até a borda da tela, com encaixe no cartão.
private struct CardRow<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 14) { content() }.scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollClipDisabled()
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
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.publicCyan.opacity(0.2)))
            .overlay(alignment: .bottomTrailing) {
                AppIcon("arrow-up-right", size: 20)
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

/// "Promoções ativas": alertas urgentes (faixa dourada com contagem regressiva) + ofertas em cartões.
struct ActivePromotionsSection: View {
    let promotions: [Promotion]
    let onSeeAll: () -> Void
    let onTap: (Promotion) -> Void

    var body: some View {
        let urgent = promotions.filter(\.isUrgentAlert)
        let normal = promotions.filter { !$0.isUrgentAlert }
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Promoções ativas", icon: "percent", trailing: .action("Ver todas", onSeeAll))
            ForEach(urgent) { promo in
                Button { onTap(promo) } label: { alert(promo) }.buttonStyle(.plain)
            }
            if !normal.isEmpty {
                CardRow {
                    ForEach(normal) { promo in
                        Button { onTap(promo) } label: { card(promo) }.buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func alert(_ promo: Promotion) -> some View {
        HStack(spacing: 12) {
            AppIcon("bell-ring", size: 20)
                .frame(width: 40, height: 40)
                .background(Color(hex: 0xEAB308, opacity: 0.2), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(promo.title.uppercased()).font(.play(.subheadline, bold: true)).lineLimit(1)
                if let description = promo.description {
                    Text(description).font(.play(.caption)).foregroundStyle(Color(hex: 0xFEF9C3, opacity: 0.8)).lineLimit(1)
                }
            }
            Spacer(minLength: 6)
            if let end = promo.expirationDate {
                HStack(spacing: 5) { AppIcon("clock", size: 13); CountdownText(until: end) }
                    .padding(.horizontal, 9).padding(.vertical, 7)
                    .background(Color(hex: 0xEAB308, opacity: 0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color(hex: 0xEAB308, opacity: 0.35)))
            }
        }
        .foregroundStyle(Color(hex: 0xFACC15))
        .padding(14)
        .background(Color(hex: 0x2A2410, opacity: 0.94), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color(hex: 0xEAB308, opacity: 0.45)))
        .accessibilityElement(children: .combine)
    }

    private func card(_ promo: Promotion) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Color(hex: 0x064E3B, opacity: 0.45)
                .overlay {
                    RemoteImage(urlString: promo.imageURL) { AppIcon("tag", size: 34).foregroundStyle(Color(hex: 0x34D399)) }
                }
                .frame(height: 88)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.surfaceLine))
            Text(promo.title).font(.play(.subheadline, bold: true)).foregroundStyle(.white).lineLimit(2).padding(.top, 4)
            Text("De: \(promo.merchantName ?? "Estabelecimento")").font(.play(.caption)).foregroundStyle(Color(hex: 0x94A3B8)).lineLimit(1)
            Spacer(minLength: 0)
            Color.surfaceLine.frame(height: 1)
            HStack {
                if promo.couponCode != nil || promo.discountValue != nil {
                    HStack(spacing: 5) {
                        AppIcon("ticket", size: 14)
                        Text(promo.discountValue ?? "Cupom").font(.play(.caption2, bold: true)).lineLimit(1)
                    }
                    .foregroundStyle(Color(hex: 0x34D399))
                    .padding(.horizontal, 8).frame(minHeight: 24)
                    .background(Color(hex: 0x064E3B, opacity: 0.5), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color(hex: 0x059669, opacity: 0.4)))
                } else {
                    Text("Oferta local").font(.play(.caption2, bold: true)).foregroundStyle(Color(hex: 0x93C5FD))
                }
                Spacer()
                AppIcon("arrow-right", size: 17).foregroundStyle(Color(hex: 0x34D399))
            }
            .frame(minHeight: 28)
        }
        .padding(14)
        .frame(width: 204, height: 232, alignment: .topLeading)
        .homeCard()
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

/// "Parceiros em destaque": carrossel horizontal; tocar abre o mesmo detalhe do Mapa.
struct PartnersSection: View {
    let partners: [Merchant]
    let onTap: (Merchant) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Parceiros em destaque", trailing: .badge("Premium"))
            CardRow {
                ForEach(partners) { partner in
                    Button { onTap(partner) } label: { card(partner) }.buttonStyle(.plain)
                }
            }
        }
    }

    private func card(_ partner: Merchant) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Color.night
                .overlay { MerchantLogo(merchant: partner, emojiSize: 38) }
                .frame(height: 112)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.surfaceLine))
                .overlay(alignment: .topLeading) {
                    Text("PARCEIRO")
                        .font(.custom(PlayFont.bold, fixedSize: 9))
                        .foregroundStyle(Color.publicCyan)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(Color.night.opacity(0.85), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.publicCyan.opacity(0.3)))
                        .padding(7)
                }
            Text(partner.name).font(.play(.subheadline, bold: true)).foregroundStyle(.white).lineLimit(1).padding(.top, 4)
            Text((partner.category ?? "Comércio").uppercased())
                .font(.play(.caption2, bold: true)).foregroundStyle(Color(hex: 0x06B6D4)).lineLimit(1)
            Color.surfaceLine.frame(height: 1).padding(.top, 6)
            HStack(spacing: 4) {
                AppIcon("map-pin", size: 13).foregroundStyle(Color.publicCyan)
                Text(Self.shortAddress(partner.address)).font(.play(.caption2, bold: true)).foregroundStyle(Color(hex: 0x93C5FD)).lineLimit(1)
                Spacer(minLength: 2)
                AppIcon("arrow-right", size: 14).foregroundStyle(Color.publicCyan)
            }
            .frame(minHeight: 22)
        }
        .padding(13)
        .frame(width: 164)
        .homeCard()
        .accessibilityElement(children: .combine)
    }

    /// Só a parte antes do traço ("Rua X, 10 - Centro" → "Rua X, 10").
    nonisolated static func shortAddress(_ address: String?) -> String {
        let first = address?.split(separator: "-").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        return first.isEmpty ? "Itacaré" : first
    }
}

/// "Alertas de desconto": cartões laranja com o fim da oferta. (O "Pagamento rápido" do web, hoje só
/// simulado, não existe aqui; ver `PromoRedeeming` para ligar um fluxo real depois.)
struct DiscountAlertsSection: View {
    let alerts: [Promotion]
    let onTap: (Promotion) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Alertas de desconto", icon: "tag", tint: .partnerGold,
                          trailing: .badge("\(alerts.count) ativa\(alerts.count > 1 ? "s" : "")"))
            CardRow {
                ForEach(alerts) { alert in
                    Button { onTap(alert) } label: { card(alert) }.buttonStyle(.plain)
                }
            }
        }
    }

    private func card(_ alert: Promotion) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(alert.title).font(.play(.headline)).lineLimit(2)
            HStack(spacing: 5) {
                AppIcon("store", size: 13)
                Text((alert.merchantName ?? "Comércio").uppercased()).font(.play(.caption2, bold: true)).lineLimit(1)
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(.black.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
            if let description = alert.description {
                Text(description).font(.play(.footnote)).opacity(0.85).lineLimit(2)
            }
            Spacer(minLength: 0)
            if let end = alert.endTime {
                HStack(spacing: 5) {
                    AppIcon("clock", size: 13)
                    Text("Encerra \(Promotion.relativeEndText(end))").font(.play(.caption2, bold: true))
                }
                .opacity(0.8)
            }
        }
        .foregroundStyle(Color.night)
        .padding(16)
        .frame(width: 260, height: 156, alignment: .topLeading)
        .background(LinearGradient(colors: [Color(hex: 0xF59E0B), Color(hex: 0xF97316)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// "Últimas notícias" com filtro por categoria.
struct NewsSection: View {
    let state: SectionState<[NewsArticle]>
    let selected: NewsCategory
    let onSelect: (NewsCategory) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Últimas notícias", icon: "newspaper")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 9) {
                    ForEach(NewsCategory.allCases) { chip($0) }
                }
            }
            .scrollClipDisabled()

            switch state {
            case .loading:
                ProgressView().tint(.publicCyan).frame(maxWidth: .infinity, minHeight: 80)
            case .failed:
                placeholder("Não foi possível carregar as notícias.")
            case let .loaded(articles):
                if articles.isEmpty {
                    placeholder("Nenhuma notícia disponível")
                } else {
                    CardRow { ForEach(articles) { card($0) } }
                }
            }
        }
    }

    private func chip(_ category: NewsCategory) -> some View {
        let isOn = selected == category
        return Button { onSelect(category) } label: {
            HStack(spacing: 7) {
                if category == .all { AppIcon("newspaper", size: 15) } else if category == .eventos { AppIcon("calendar-days", size: 15) } else {
                    Image(systemName: category.symbol).font(.system(size: 12))
                }
                Text(category.label).font(.play(.footnote, bold: true))
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .foregroundStyle(isOn ? .white : Color(hex: 0xE5E7EB))
            .background(isOn ? Color.brand : Color(hex: 0x334155, opacity: 0.75), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(isOn ? 0 : 0.15)))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func placeholder(_ text: String) -> some View {
        Text(text).font(.play(.footnote)).foregroundStyle(Color(hex: 0x94A3B8))
            .frame(maxWidth: .infinity, minHeight: 74)
            .homeCard(radius: 18)
    }

    private func card(_ article: NewsArticle) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Color(hex: 0x1F2937)
                .overlay { RemoteImage(urlString: article.imageURL) { AppIcon("newspaper", size: 30).foregroundStyle(.white.opacity(0.18)) } }
                .frame(height: 112)
                .clipped()
                .overlay(alignment: .topLeading) {
                    if let category = article.category {
                        Text(category.capitalized)
                            .font(.play(.caption2, bold: true))
                            .padding(.horizontal, 9).padding(.vertical, 4)
                            .background(Self.color(for: category), in: RoundedRectangle(cornerRadius: 6))
                            .foregroundStyle(.white)
                            .padding(10)
                    }
                }
            VStack(alignment: .leading, spacing: 5) {
                Text(article.title).font(.play(.subheadline, bold: true)).foregroundStyle(.white).lineLimit(2)
                if let summary = article.summary {
                    Text(summary).font(.play(.caption)).foregroundStyle(Color(hex: 0xCBD5E1)).lineLimit(2)
                }
                Spacer(minLength: 0)
                if let date = article.createdAt {
                    Text(date.formatted(Date.RelativeFormatStyle(presentation: .named, unitsStyle: .wide, locale: Locale(identifier: "pt_BR"))))
                        .font(.play(.caption2)).foregroundStyle(Color(hex: 0x94A3B8))
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 124, maxHeight: 124, alignment: .topLeading)
        }
        .frame(width: 226)
        .homeCard(radius: 20)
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

/// "Na agenda": próximos eventos, com a aquarela padrão quando não há foto.
struct EventsSection: View {
    let events: [CityEvent]
    let onSeeAll: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Na agenda", icon: "calendar-days", tint: .publicCyan, trailing: .action("Ver todos", onSeeAll))
            CardRow {
                ForEach(events) { event in
                    Button(action: onSeeAll) { card(event) }.buttonStyle(.plain)
                }
            }
        }
    }

    private func card(_ event: CityEvent) -> some View {
        let hasPhoto = !(event.imageURL ?? "").isEmpty
        return ZStack(alignment: .bottomLeading) {
            Color.night
            if hasPhoto {
                Color.clear.overlay { RemoteImage(urlString: event.imageURL) { banner(event) } }
                LinearGradient(stops: [.init(color: .clear, location: 0.3), .init(color: Color.night.opacity(0.95), location: 0.9)], startPoint: .top, endPoint: .bottom)
            } else {
                banner(event)
            }
            VStack(alignment: .leading, spacing: 7) {
                Text((event.category ?? "Evento").uppercased())
                    .font(.custom(PlayFont.bold, fixedSize: 10))
                    .foregroundStyle(Color(hex: 0xDBEAFE))
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Color(hex: 0x1E3A8A, opacity: 0.85), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color(hex: 0x3B82F6, opacity: 0.5)))
                Text(event.title).font(.play(.headline)).foregroundStyle(.white).lineLimit(2)
                if let location = event.location {
                    HStack(spacing: 5) {
                        AppIcon("map-pin", size: 14).foregroundStyle(Color.publicCyan)
                        Text(location).font(.play(.caption, bold: true)).foregroundStyle(Color.nightText).lineLimit(1)
                    }
                }
            }
            .padding(16)
        }
        .frame(width: 204, height: 244)
        .overlay(alignment: .topTrailing) {
            if let badge = event.badge {
                VStack(spacing: 1) {
                    Text(badge.month.uppercased()).font(.play(.caption2, bold: true)).foregroundStyle(Color(hex: 0x7DD3FC))
                    Text(badge.day).font(.play(.headline)).foregroundStyle(.white)
                }
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(Color(hex: 0x475569, opacity: 0.85), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(.white.opacity(0.25)))
                .padding(12)
            }
        }
        .homeCard()
        .accessibilityElement(children: .combine)
    }

    private func banner(_ event: CityEvent) -> some View {
        Image(event.bannerAsset)
            .resizable()
            .scaledToFit()
            .frame(maxWidth: .infinity)
            .background(Color(hex: 0xFFFCF6))
            .frame(maxHeight: .infinity, alignment: .top)
            .accessibilityHidden(true)
    }
}
