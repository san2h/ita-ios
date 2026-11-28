import SwiftUI

/// Envia o e-mail de redefinição. O link abre a página web de nova senha (mesmo fluxo do app web).
struct ForgotPasswordView: View {
    let auth: AuthServicing

    @State private var email = ""
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var sent = false

    var body: some View {
        ZStack {
            AuthBackground()
            ScrollView {
                VStack(spacing: 24) {
                    AuthLogo()
                    AuthCard {
                        Text("Informe o e-mail da sua conta e enviaremos um link para criar uma nova senha.")
                            .font(.play(.footnote))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)

                        if sent {
                            InlineMessage(text: "Pronto! Confira sua caixa de entrada (e o spam) e toque no link.", kind: .success)
                        }
                        if let errorMessage {
                            InlineMessage(text: errorMessage)
                        }

                        IconField(systemImage: "envelope") {
                            TextField("Seu e-mail", text: $email)
                                .textContentType(.username)
                                .keyboardType(.emailAddress)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }
                        Button {
                            Task { await send() }
                        } label: {
                            if isLoading { ProgressView().tint(.white) } else { Text("Enviar link") }
                        }
                        .buttonStyle(.brandPrimary)
                        .disabled(email.isEmpty || isLoading)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
        .navigationTitle("Recuperar senha")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func send() async {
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
