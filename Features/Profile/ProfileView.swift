import SwiftUI

/// Perfil provisório: convida o visitante a entrar; logado, mostra conta, plano e sair.
/// (A tela completa de Perfil/XP vem numa etapa própria.)
struct ProfileView: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var isSigningOut = false

    private var session: SessionStore { environment.session }

    var body: some View {
        Group {
            switch session.state {
            case .loading:
                ProgressView()
            case .signedOut:
                signedOut
            case .signedIn:
                signedIn
            }
        }
        .navigationTitle("Perfil")
        .safeAreaInset(edge: .bottom) {
            if session.state == .signedOut, environment.aiConsent.isGranted {
                Button("Revogar consentimento do Guia IA") { environment.aiConsent.revoke() }
                    .font(.play(.footnote))
                    .padding(.vertical, 10)
            }
        }
    }

    /// Permite desfazer o consentimento de IA de terceiros dado no Guia IA (a aba volta a pedir o aceite).
    @ViewBuilder
    private var privacySection: some View {
        if environment.aiConsent.isGranted {
            Section {
                Button("Revogar consentimento do Guia IA") { environment.aiConsent.revoke() }
                    .font(.play(.body))
            } header: {
                Text("Privacidade")
            } footer: {
                Text("O Guia IA envia suas mensagens a provedores de IA de terceiros. Ao revogar, ele volta a pedir sua permissão antes de funcionar.")
            }
        }
    }

    private var signedOut: some View {
        ContentUnavailableView {
            Label("Entre na sua conta", systemImage: "person.crop.circle")
                .font(.play(.title2, bold: true))
        } description: {
            Text("Faça check-in nos comércios, acumule XP e acesse o +iTA Premium.")
                .font(.play(.body))
        } actions: {
            Button("Entrar ou criar conta") { environment.isPresentingLogin = true }
                .buttonStyle(.brandPrimary)
                .fixedSize()
        }
    }

    private var signedIn: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: 48))
                        .foregroundStyle(Color.brand)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(session.displayName)
                            .font(.play(.headline))
                        planBadge
                    }
                }
                .padding(.vertical, 4)
            }

            privacySection

            Section {
                Button(role: .destructive) {
                    Task { await signOut() }
                } label: {
                    if isSigningOut { ProgressView() } else { Text("Sair da conta").font(.play(.body)) }
                }
            }
        }
    }

    private var planBadge: some View {
        Text(session.isPremium ? "Premium" : "Gratuito")
            .font(.play(.caption, bold: true))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background((session.isPremium ? Color.partnerGold : Color.secondary).opacity(0.2), in: Capsule())
            .foregroundStyle(session.isPremium ? Color.partnerGold : Color.secondary)
    }

    private func signOut() async {
        isSigningOut = true
        defer { isSigningOut = false }
        try? await environment.auth.signOut()
    }
}
