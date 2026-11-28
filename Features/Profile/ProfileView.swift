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
                .frame(maxWidth: 280)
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
