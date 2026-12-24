import SwiftUI

/// Moldura das boas-vindas: foto da rua com o cartão de vidro no centro (`Onboarding.jsx`).
private struct OnboardingFrame<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                AuthCard { content().frame(maxWidth: .infinity) }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 24)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background { AuthBackground(backdrop: .onboarding) }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }
}

/// Botões das boas-vindas: dourado (Premium), verde (entrar no app) e navy (já tenho conta).
private struct OnboardingButtonStyle: ButtonStyle {
    enum Kind { case gold, green, navy, cyan }
    var kind: Kind
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        configuration.label
            .font(.play(.headline))
            .lineLimit(1).minimumScaleFactor(0.75)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 54)
            .foregroundStyle(kind == .navy ? .white : (kind == .gold ? Color(hex: 0x422006) : Color.night))
            .background {
                switch kind {
                case .gold: shape.fill(LinearGradient(colors: [Color(hex: 0xFBBF24), Color(hex: 0xEAB308)], startPoint: .leading, endPoint: .trailing))
                case .green: shape.fill(Color.brand)
                case .navy: shape.fill(Color.surface).overlay(shape.strokeBorder(Color.surfaceLine))
                case .cyan: shape.fill(Color(hex: 0x06B6D4))
                }
            }
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.6)
    }
}

/// Primeira abertura, para quem ainda não tem conta: boas-vindas → benefícios → impacto → cadastro.
struct WelcomeView: View {
    enum Step { case welcome, benefits, impact }
    enum Choice { case register, login, visitor }

    @Environment(AppEnvironment.self) private var environment
    @State var step: Step = .welcome
    @State private var seatsLeft: Int?
    let onFinish: (Choice) -> Void

    var body: some View {
        OnboardingFrame {
            switch step {
            case .welcome: welcome
            case .benefits: benefits
            case .impact: impact
            }
        }
        .animation(.easeOut(duration: 0.2), value: step)
        .task { seatsLeft = await environment.auth.premiumSeatsLeft() }
    }

    private var isSoldOut: Bool { seatsLeft.map { $0 <= 0 } ?? false }

    private var welcome: some View {
        VStack(spacing: 14) {
            AuthLogo(width: 160, isOnDark: true)
            Text("Venha pra cá!").font(.play(.title2, bold: true)).accessibilityAddTraits(.isHeader)
            Text("A plataforma que conecta comércio, comunidade e cultura da nossa cidade.")
                .font(.play(.subheadline)).foregroundStyle(Color.nightText).multilineTextAlignment(.center)

            VStack(spacing: 6) {
                HStack(spacing: 7) { AppIcon("crown", size: 18); Text("FASE BETA").font(.play(.subheadline, bold: true)) }
                    .foregroundStyle(Color(hex: 0xFCD34D))
                (Text("Os ") + Text("primeiros 200 cadastros").font(.play(.footnote, bold: true)) + Text(" ganham o plano ")
                    + Text("Premium").font(.play(.footnote, bold: true)) + Text("."))
                    .font(.play(.footnote)).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if let seatsLeft {
                    Text(isSoldOut ? "Vagas beta esgotadas" : "Restam \(seatsLeft) vagas")
                        .font(.play(.caption, bold: true)).foregroundStyle(Color(hex: 0xFCD34D))
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(Color.partnerGold.opacity(0.1), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.partnerGold.opacity(0.4)))

            if !isSoldOut {
                Button { step = .benefits } label: { HStack(spacing: 8) { AppIcon("crown", size: 18); Text("Quero ser Premium (Beta)") } }
                    .buttonStyle(OnboardingButtonStyle(kind: .gold))
            }
            Button { onFinish(.login) } label: { HStack(spacing: 8) { AppIcon("log-in", size: 18); Text("Já tenho conta") } }
                .buttonStyle(OnboardingButtonStyle(kind: .navy))
            Button { onFinish(.visitor) } label: {
                HStack(spacing: 8) { AppIcon("compass", size: 18); Text("Continuar como visitante").font(.play(.subheadline, bold: true)) }
                    .foregroundStyle(Color.cyanSoft).frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private var benefits: some View {
        VStack(spacing: 12) {
            Text("Seus Benefícios Premium").font(.play(.title3, bold: true)).padding(.bottom, 8).accessibilityAddTraits(.isHeader)
            ForEach(OnboardingContent.benefits) { item in
                HStack(spacing: 14) {
                    Image(systemName: item.symbol).foregroundStyle(Color.publicCyan)
                        .frame(width: 42, height: 42)
                        .background(Color(hex: 0x172554), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title).font(.play(.subheadline, bold: true))
                        Text(item.description).font(.play(.caption)).foregroundStyle(Color(hex: 0x93C5FD))
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "checkmark").font(.footnote.bold()).foregroundStyle(Color(hex: 0x34D399))
                }
                .padding(12)
                .background(Color.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.surfaceLine))
                .accessibilityElement(children: .combine)
            }
            HStack(spacing: 10) {
                backButton(to: .welcome)
                Button { step = .impact } label: { HStack(spacing: 8) { Text("Continuar"); AppIcon("arrow-right", size: 18) } }
                    .buttonStyle(OnboardingButtonStyle(kind: .cyan))
            }
            .padding(.top, 8)
        }
    }

    private var impact: some View {
        VStack(spacing: 14) {
            Image(systemName: "heart").font(.system(size: 42)).foregroundStyle(Color(hex: 0xEC4899)).accessibilityHidden(true)
            Text("Impacto Social Real").font(.play(.title3, bold: true)).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 2), spacing: 12) {
                ForEach(OnboardingContent.impact) { item in
                    VStack(spacing: 5) {
                        Image(systemName: item.symbol).foregroundStyle(Color.publicCyan).padding(.bottom, 3)
                        Text(item.title).font(.play(.footnote, bold: true))
                        Text(item.description).font(.play(.caption2)).foregroundStyle(Color(hex: 0x93C5FD))
                    }
                    .multilineTextAlignment(.center)
                    .padding(12)
                    .frame(maxWidth: .infinity, minHeight: 112)
                    .background(Color.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.surfaceLine))
                    .accessibilityElement(children: .combine)
                }
            }
            HStack(spacing: 10) {
                backButton(to: .benefits)
                Button { onFinish(.register) } label: { HStack(spacing: 8) { Text("Criar minha conta Premium"); AppIcon("arrow-right", size: 18) } }
                    .buttonStyle(OnboardingButtonStyle(kind: .gold))
            }
            .padding(.top, 6)
        }
    }

    private func backButton(to previous: Step) -> some View {
        Button { step = previous } label: { AppIcon("arrow-right", size: 20).rotationEffect(.degrees(180)) }
            .buttonStyle(OnboardingButtonStyle(kind: .navy))
            .frame(width: 58)
            .accessibilityLabel("Voltar")
    }
}

/// Resultado do cadastro: mostra o plano (Premium Beta ou conta gratuita) e marca
/// `user_metadata.onboarded = true`, como o passo final do Onboarding.jsx.
struct OnboardingView: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var isSaving = false
    @State private var errorMessage: String?

    private var session: SessionStore { environment.session }

    var body: some View {
        OnboardingFrame {
            VStack(spacing: 14) {
                AuthLogo(width: 150, isOnDark: true).padding(.bottom, 6)
                if session.userType == nil {
                    ProgressView().controlSize(.large).tint(.publicCyan)
                    Text("Ativando seu acesso...").font(.play(.title3, bold: true))
                } else if session.isPremium {
                    result(icon: "crown.fill", tint: .partnerGold, title: "Você é Premium Beta!",
                           text: "Todas as funções do +iTACARÉ estão liberadas para você.")
                } else {
                    result(icon: "checkmark", tint: Color(hex: 0x34D399), title: "Conta criada!",
                           text: "As vagas Premium do beta já foram preenchidas. Você pode explorar o app e assinar o Premium quando quiser.")
                }
                if let errorMessage { InlineMessage(text: errorMessage) }
                if session.userType != nil {
                    Button { Task { await finish() } } label: {
                        if isSaving { Text("Preparando app...") } else { HStack(spacing: 8) { Text("Entrar no App"); AppIcon("arrow-right", size: 18) } }
                    }
                    .buttonStyle(OnboardingButtonStyle(kind: .green))
                    .disabled(isSaving)
                    .padding(.top, 10)
                }
            }
        }
        .interactiveDismissDisabled()
    }

    @ViewBuilder
    private func result(icon: String, tint: Color, title: String, text: String) -> some View {
        Image(systemName: icon).font(.system(size: 50, weight: .semibold)).foregroundStyle(tint).accessibilityHidden(true)
        Text(title).font(.play(.title2, bold: true)).accessibilityAddTraits(.isHeader)
        Text(text).font(.play(.subheadline)).foregroundStyle(Color(hex: 0x93C5FD)).multilineTextAlignment(.center)
    }

    private func finish() async {
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            try await environment.auth.completeOnboarding()
            session.markOnboarded()
        } catch {
            errorMessage = AuthErrorMessage.text(for: error, context: .onboarding)
        }
    }
}

/// Textos do Onboarding.jsx (mantidos idênticos).
enum OnboardingContent {
    struct Item: Identifiable {
        let symbol: String
        let title: String
        let description: String
        var id: String { title }
    }

    static let benefits: [Item] = [
        Item(symbol: "crown.fill", title: "Menu +iTA Liberado", description: "Acesso total a todas as funções"),
        Item(symbol: "tag.fill", title: "Descontos Premium", description: "Ofertas exclusivas na cidade"),
        Item(symbol: "box.truck.fill", title: "Delivery & Serviços", description: "Acesso prioritário"),
        Item(symbol: "circle.circle.fill", title: "iTaCoins Extra", description: "Bônus e multiplicador de XP"),
    ]

    static let impact: [Item] = [
        Item(symbol: "heart.fill", title: "Comércio local", description: "Apoie os pequenos negócios"),
        Item(symbol: "graduationcap.fill", title: "Cultura", description: "Fortaleça projetos educacionais"),
        Item(symbol: "trophy.fill", title: "Esporte", description: "Incentive ligas locais"),
        Item(symbol: "arrow.triangle.2.circlepath", title: "Economia circular", description: "Movimente nossa cidade"),
    ]
}
