import SwiftUI

/// Topo da Home (`TopBar.jsx`): saudação à esquerda e o sino à direita.
struct HomeTopBar: View {
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Olá, \(environment.session.firstName ?? "Explorador")!")
                    .font(.play(.headline)).foregroundStyle(.white).lineLimit(1)
                Text("Bem-vindo ao +iTACARÉ")
                    .font(.play(.caption)).foregroundStyle(Color(hex: 0xCFFAFE)).lineLimit(1)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer()
            if environment.session.userID != nil {
                NotificationBellButton().frame(width: 44, height: 44)
            } else {
                // Visitante: o sino pede a conta, como no Android.
                Button { environment.isPresentingLogin = true } label: {
                    AppIcon("bell", size: 24).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .tint(Color(hex: 0xA5F3FC))
                .accessibilityLabel("Notificações")
                .accessibilityHint("Entre na sua conta para ver")
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 4)
        .padding(.bottom, 10)
        .background {
            // Desfoca o que passa por baixo ao rolar (backdrop-blur do Android) e some na borda.
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(LinearGradient(colors: [Color.surface.opacity(0.95), Color.surface.opacity(0.7)], startPoint: .top, endPoint: .bottom))
                .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.86), .init(color: .clear, location: 1)],
                                     startPoint: .top, endPoint: .bottom))
                .ignoresSafeArea(edges: .top)
        }
    }
}

/// Barra de acesso ao Guia IA. O texto abre a conversa; o microfone abre já ouvindo.
struct GuideBar: View {
    let onOpen: () -> Void
    let onVoice: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onOpen) {
                HStack(spacing: 10) {
                    AppIcon("sparkles", size: 22).foregroundStyle(Color.publicCyan)
                    Text("Pergunte ao Guia IA…").font(.play(.subheadline)).foregroundStyle(Color(hex: 0xCBD5E1)).lineLimit(1)
                    Spacer(minLength: 0)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Abrir o Guia IA")
            Button(action: onVoice) {
                AppIcon("mic", size: 19).foregroundStyle(Color.night)
                    .frame(width: 38, height: 38)
                    .background(Color.publicCyan, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Falar com o Guia IA")
        }
        .padding(.leading, 14)
        .padding(.trailing, 4)
        .frame(height: 46)
        .background(Color.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.publicCyan.opacity(0.5)))
    }
}

/// Sem anúncio no topo, os parceiros se revezam (10 s cada, em ordem sorteada).
struct PartnerSpotlight: View {
    let partners: [Merchant]
    let onTap: (Merchant) -> Void
    @State private var index = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let secondsPerPartner = 10

    /// Quem tem logo aparece; sem nenhum logo, todos.
    nonisolated static func candidates(_ partners: [Merchant]) -> [Merchant] {
        let withLogo = partners.filter { $0.resolvedLogoURL != nil }
        return withLogo.isEmpty ? partners : withLogo
    }

    var body: some View {
        if !partners.isEmpty {
            let partner = partners[index % partners.count]
            Button { onTap(partner) } label: { card(partner) }
                .buttonStyle(.plain)
                .accessibilityLabel("Parceiro \(partner.name). Abrir página")
                .task(id: partners.count) {
                    index = 0
                    while !Task.isCancelled, partners.count > 1 {
                        try? await Task.sleep(for: .seconds(Self.secondsPerPartner))
                        if Task.isCancelled { return }
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.6)) { index += 1 }
                    }
                }
        }
    }

    private func card(_ partner: Merchant) -> some View {
        HStack(spacing: 16) {
            logo(partner)
                .frame(width: 72, height: 72)
                .background(.white)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Image("PartnerSeal").resizable().scaledToFit().frame(height: 26)
                    Text("PARCEIRO +ITACARÉ").font(.play(.caption2, bold: true)).foregroundStyle(Color(hex: 0xFCD34D))
                }
                Text(partner.name).font(.play(.headline)).foregroundStyle(.white).lineLimit(2).shadow(radius: 2)
                if let category = partner.category {
                    Text(category).font(.play(.caption, bold: true)).foregroundStyle(Color(hex: 0xA5F3FC)).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            AppIcon("arrow-right", size: 18).foregroundStyle(Color.publicCyan)
        }
        .id(partner.id)
        .transition(.opacity)
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity, minHeight: 112)
        .background { cover(partner) }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.publicCyan.opacity(0.2)))
    }

    @ViewBuilder private func logo(_ partner: Merchant) -> some View {
        if let url = partner.resolvedLogoURL {
            AsyncImage(url: url) { phase in
                if let image = phase.image { image.resizable().scaledToFit().padding(4) } else { Text(partner.style.emoji).font(.system(size: 32)) }
            }
        } else {
            Text(partner.style.emoji).font(.system(size: 32))
        }
    }

    /// Foto de capa do comércio, escurecida para o texto continuar legível.
    private func cover(_ partner: Merchant) -> some View {
        ZStack {
            LinearGradient(colors: [Color.surface, Color(hex: 0x0D1D3A), Color.surface], startPoint: .topLeading, endPoint: .bottomTrailing)
            if let url = MerchantImage.url(from: [partner.bannerURL]) {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                            .overlay(LinearGradient(colors: [Color.night.opacity(0.9), Color.night.opacity(0.65), Color.night.opacity(0.3)],
                                                    startPoint: .leading, endPoint: .trailing))
                    }
                }
            }
        }
    }
}
