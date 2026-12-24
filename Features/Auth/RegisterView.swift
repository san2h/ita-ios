import SwiftUI

/// Cadastro igual ao do Android (`Register.jsx`): cartão de vidro sobre a foto, com aceite obrigatório dos termos.
struct RegisterView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model: RegisterViewModel

    private let palette = FormPalette(scheme: .dark)

    init(model: RegisterViewModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        ScrollView {
            AuthCard {
                AuthLogo(width: 176, isOnDark: true).padding(.bottom, 4)
                if let success = model.successMessage { InlineMessage(text: success, kind: .success) }
                if let error = model.errorMessage { InlineMessage(text: error) }
                switch model.step {
                case .form: form
                case .emailCode: codeForm
                }
                Button { dismiss() } label: {
                    (Text("Já tem uma conta? ").foregroundStyle(palette.support)
                        + Text("Fazer login").foregroundStyle(palette.link).font(.play(.subheadline, bold: true)))
                        .font(.play(.subheadline))
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background { AuthBackground(backdrop: .register) }
        .navigationTitle("Criar conta")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .environment(\.colorScheme, .dark)
    }

    @ViewBuilder
    private var form: some View {
        IconField(icon: "mail") {
            TextField("", text: $model.email, prompt: Text("Seu melhor e-mail").foregroundStyle(palette.placeholder))
                .textContentType(.username)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityLabel("Seu melhor e-mail")
        }
        PasswordField(placeholder: "Crie sua senha", text: $model.password, contentType: .newPassword)
        PasswordField(placeholder: "Confirme sua senha", text: $model.confirmPassword, contentType: .newPassword)

        HStack(alignment: .top, spacing: 6) {
            Button { model.acceptedTerms.toggle() } label: {
                Image(systemName: model.acceptedTerms ? "checkmark.square.fill" : "square")
                    .font(.system(size: 22))
                    .foregroundStyle(model.acceptedTerms ? Color.brand : .white)
                    .frame(width: 34, height: 44, alignment: .top)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Li e aceito os Termos de Uso e a Política de Privacidade")
            .accessibilityAddTraits(model.acceptedTerms ? .isSelected : [])
            Text(LegalText.links(before: "Li e aceito os ", after: ", inclusive a regra de que conteúdo ofensivo ou abusivo não é permitido.",
                                 linkColor: palette.link))
                .font(.play(.footnote))
                .foregroundStyle(palette.support)
                .tint(palette.link)
                .frame(maxWidth: .infinity, alignment: .leading)
        }

        Button { Task { await model.signUp() } } label: {
            if model.isLoading { ProgressView().tint(.white) } else { Text("Criar minha Conta") }
        }
        .buttonStyle(.brandPrimary)
        .disabled(!model.canSubmit)
    }

    @ViewBuilder
    private var codeForm: some View {
        Text("Código de 6 dígitos enviado para \(model.email)")
            .font(.play(.footnote))
            .foregroundStyle(palette.support)
            .multilineTextAlignment(.center)
        OneTimeCodeField(code: $model.code)
        Button { Task { await model.verifyCode() } } label: {
            if model.isLoading { ProgressView().tint(.white) } else { Text("Verificar Código") }
        }
        .buttonStyle(.brandPrimary)
        .disabled(!model.canVerify)
        Button("Reenviar código por e-mail") { Task { await model.resendCode() } }
            .font(.play(.footnote, bold: true))
            .tint(palette.link)
    }
}
