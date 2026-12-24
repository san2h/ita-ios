import SwiftUI

/// Envia o e-mail de redefinição. O link abre a página web de nova senha (mesmo fluxo do app web).
struct ForgotPasswordView: View {
    let auth: AuthServicing

    @State private var email = ""
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var sent = false

    private let palette = FormPalette(scheme: .light)

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 8) {
                    AuthLogo(width: 176)
                    Text("Recuperar Senha").font(.play(.title2, bold: true)).foregroundStyle(palette.text)
                        .accessibilityAddTraits(.isHeader)
                    Text("Insira seu e-mail para receber o link de redefinição.")
                        .font(.play(.footnote)).foregroundStyle(palette.support)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 260)
                }
                AuthCard {
                    if sent {
                        InlineMessage(text: "Pronto! Confira sua caixa de entrada (e o spam) e toque no link.", kind: .success)
                    }
                    if let errorMessage { InlineMessage(text: errorMessage) }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("E-MAIL").font(.play(.caption2, bold: true)).foregroundStyle(palette.support).padding(.leading, 4)
                        IconField(icon: "mail") {
                            TextField("", text: $email, prompt: Text(verbatim: "seuemail@exemplo.com").foregroundStyle(palette.placeholder))
                                .textContentType(.username)
                                .keyboardType(.emailAddress)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .accessibilityLabel("E-mail")
                        }
                    }
                    Button { Task { await send() } } label: {
                        Group { if isLoading { ProgressView().tint(.white) } else { Text("Enviar Link").font(.play(.headline)) } }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .background(Color(hex: 0x111827), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(isLoading)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity)
        }
        .background { AuthBackground() }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.light, for: .navigationBar)
        .environment(\.colorScheme, .light)
    }

    private func send() async {
        guard email.contains("@") else {
            errorMessage = "Digite o e-mail da sua conta."
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            try await auth.sendPasswordReset(email: email)
            sent = true
        } catch {
            errorMessage = AuthErrorMessage.text(for: error, context: .passwordReset)
        }
    }
}
