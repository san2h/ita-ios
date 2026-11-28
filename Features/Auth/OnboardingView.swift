import SwiftUI

/// Boas-vindas após criar conta. Mostra o status do plano (Premium Beta ou conta gratuita)
/// e marca `user_metadata.onboarded = true`, como o Onboarding.jsx do app web.
struct OnboardingView: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var isSaving = false
    @State private var errorMessage: String?

    private var session: SessionStore { environment.session }

    var body: some View {
        ZStack {
            AuthBackground()
            ScrollView {
                VStack(spacing: 28) {
                    VStack(spacing: 8) {
                        Text("Venha pra")
                            .font(.play(.title2, bold: true))
                        AuthLogo()
                        Text("A plataforma que conecta comércio, comunidade e cultura da nossa cidade.")
                            .font(.play(.subheadline))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }

                    statusCard

                    section("Seus Benefícios Premium", items: OnboardingContent.benefits)
                    section("Impacto Social Real", items: OnboardingContent.impact)

                    if let errorMessage {
                        InlineMessage(text: errorMessage)
                    }

                    Button {
                        Task { await finish() }
                    } label: {
                        if isSaving { ProgressView().tint(.white) } else { Text("Começar a explorar") }
                    }
                    .buttonStyle(.brandPrimary)
                    .disabled(isSaving || session.userType == nil)
                }
                .padding(20)
            }
        }
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled()
    }

    @ViewBuilder
    private var statusCard: some View {
        AuthCard {
            if session.userType == nil {
                ProgressView()
                Text("Ativando seu acesso...")
                    .font(.play(.headline))
            } else if session.isPremium {
                Image(systemName: "crown.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(Color.partnerGold)
                Text("Você é Premium Beta!")
                    .font(.play(.title2, bold: true))
                Text("Todas as funções do +iTACARÉ estão liberadas para você.")
                    .font(.play(.subheadline))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            } else {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(Color.brand)
                Text("Conta criada!")
                    .font(.play(.title2, bold: true))
                Text("As vagas Premium do beta já foram preenchidas. Você pode explorar o app e assinar o Premium quando quiser.")
                    .font(.play(.subheadline))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func section(_ title: String, items: [OnboardingContent.Item]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.play(.title3, bold: true))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        Image(systemName: item.symbol)
                            .font(.title3)
                            .foregroundStyle(Color.brand)
                        Text(item.title)
                            .font(.play(.subheadline, bold: true))
                        Text(item.description)
                            .font(.play(.caption))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
                    .padding(12)
                    .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .accessibilityElement(children: .combine)
                }
            }
        }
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
