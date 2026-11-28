import SwiftUI

struct RegisterView: View {
    @State private var model: RegisterViewModel

    init(model: RegisterViewModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        ZStack {
            AuthBackground()
            ScrollView {
                VStack(spacing: 24) {
                    AuthLogo()
                    AuthCard {
                        if let success = model.successMessage {
                            InlineMessage(text: success, kind: .success)
                        }
                        if let error = model.errorMessage {
                            InlineMessage(text: error)
                        }
                        switch model.step {
                        case .form: form
                        case .emailCode: codeForm
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .navigationTitle("Criar conta")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private var form: some View {
        IconField(systemImage: "envelope") {
            TextField("Seu melhor e-mail", text: $model.email)
                .textContentType(.username)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
        IconField(systemImage: "lock") {
            SecureField("Crie sua senha", text: $model.password)
                .textContentType(.newPassword)
        }
        IconField(systemImage: "lock.rotation") {
            SecureField("Confirme sua senha", text: $model.confirmPassword)
                .textContentType(.newPassword)
        }
        Button {
            Task { await model.signUp() }
        } label: {
            if model.isLoading { ProgressView().tint(.white) } else { Text("Criar minha conta") }
        }
        .buttonStyle(.brandPrimary)
        .disabled(!model.canSubmit)
    }

    @ViewBuilder
    private var codeForm: some View {
        Text("Código de 6 dígitos enviado para \(model.email)")
            .font(.play(.footnote))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
        OneTimeCodeField(code: $model.code)
        Button {
            Task { await model.verifyCode() }
        } label: {
            if model.isLoading { ProgressView().tint(.white) } else { Text("Verificar código") }
        }
        .buttonStyle(.brandPrimary)
        .disabled(!model.canVerify)
        Button("Reenviar código por e-mail") {
            Task { await model.resendCode() }
        }
        .font(.play(.footnote))
    }
}
