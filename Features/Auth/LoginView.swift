import AuthenticationServices
import SwiftUI

enum AuthDestination: Hashable {
    case register
    case forgotPassword
}

/// Login: Apple, Google, e-mail/senha e celular (SMS). Aberto como folha quando uma ação exige conta.
struct LoginView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss
    @State private var model: LoginViewModel
    @State private var path: [AuthDestination]

    init(model: LoginViewModel, initialPath: [AuthDestination] = []) {
        _model = State(initialValue: model)
        _path = State(initialValue: initialPath)
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                AuthBackground()
                ScrollView {
                    VStack(spacing: 24) {
                        AuthLogo()
                            .padding(.top, 8)
                        AuthCard {
                            switch model.step {
                            case .form: signInOptions
                            case .phoneCode: phoneCodeForm
                            }
                        }
                        if model.step == .form {
                            NavigationLink(value: AuthDestination.register) {
                                (Text("Novo na comunidade? ").foregroundStyle(.secondary)
                                    + Text("Crie sua conta agora").foregroundStyle(Color.brand).bold())
                                    .font(.play(.footnote))
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 32)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fechar") { dismiss() }
                        .font(.play(.body))
                }
            }
            .navigationDestination(for: AuthDestination.self) { destination in
                switch destination {
                case .register:
                    RegisterView(model: RegisterViewModel(auth: environment.auth))
                case .forgotPassword:
                    ForgotPasswordView(auth: environment.auth)
                }
            }
        }
        .preferredColorScheme(.dark)
        .tint(Color.brand)
    }

    // MARK: Opções de acesso

    @ViewBuilder
    private var signInOptions: some View {
        SignInWithAppleButton(.continue) { request in
            model.prepareAppleRequest(request)
        } onCompletion: { result in
            Task { await model.handleAppleResult(result) }
        }
        .signInWithAppleButtonStyle(.white)
        .frame(height: 50)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

        Button {
            Task { await model.signInWithGoogle() }
        } label: {
            Label("Continuar com o Google", systemImage: "globe")
        }
        .buttonStyle(.brandLight)
        .disabled(model.isLoading)

        divider

        Picker("Forma de acesso", selection: $model.method) {
            ForEach(LoginViewModel.Method.allCases) { method in
                Text(method.rawValue).tag(method)
            }
        }
        .pickerStyle(.segmented)

        if let error = model.errorMessage {
            InlineMessage(text: error)
        }

        switch model.method {
        case .email: emailForm
        case .phone: phoneForm
        }
    }

    private var divider: some View {
        HStack(spacing: 12) {
            Rectangle().frame(height: 1).foregroundStyle(.white.opacity(0.12))
            Text("ou entre com")
                .font(.play(.caption, bold: true))
                .textCase(.uppercase)
                .foregroundStyle(.secondary)
                .fixedSize()
            Rectangle().frame(height: 1).foregroundStyle(.white.opacity(0.12))
        }
    }

    @ViewBuilder
    private var emailForm: some View {
        IconField(systemImage: "envelope") {
            TextField("Seu e-mail", text: $model.email)
                .textContentType(.username)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
        IconField(systemImage: "lock") {
            SecureField("Sua senha", text: $model.password)
                .textContentType(.password)
                .submitLabel(.go)
                .onSubmit { Task { await model.signInWithEmail() } }
        }
        Button {
            Task { await model.signInWithEmail() }
        } label: {
            loadingLabel("Entrar na conta")
        }
        .buttonStyle(.brandPrimary)
        .disabled(!model.canSubmitEmail)

        NavigationLink("Esqueci minha senha", value: AuthDestination.forgotPassword)
            .font(.play(.footnote))
    }

    @ViewBuilder
    private var phoneForm: some View {
        IconField(systemImage: "phone") {
            TextField("DDD + número (ex.: 73999999999)", text: $model.phone)
                .textContentType(.telephoneNumber)
                .keyboardType(.phonePad)
        }
        Button {
            Task { await model.sendPhoneCode() }
        } label: {
            loadingLabel("Receber código por SMS")
        }
        .buttonStyle(.brandPrimary)
        .disabled(!model.canSubmitPhone)
    }

    // MARK: Código do SMS

    @ViewBuilder
    private var phoneCodeForm: some View {
        VStack(spacing: 4) {
            Text("Digite o código enviado para")
                .font(.play(.footnote))
                .foregroundStyle(.secondary)
            Text(model.phone)
                .font(.play(.headline))
                .foregroundStyle(Color.brand)
        }

        if let error = model.errorMessage {
            InlineMessage(text: error)
        }

        OneTimeCodeField(code: $model.code)

        Button {
            Task { await model.verifyPhoneCode() }
        } label: {
            loadingLabel("Verificar e entrar")
        }
        .buttonStyle(.brandPrimary)
        .disabled(!model.canSubmitCode)

        Button("Voltar para opções de acesso") { model.backToForm() }
            .font(.play(.footnote))
            .foregroundStyle(.secondary)
    }

    @ViewBuilder
    private func loadingLabel(_ title: String) -> some View {
        if model.isLoading {
            ProgressView().tint(.white)
        } else {
            Text(title)
        }
    }
}

/// Campo de código de 6 dígitos. `.oneTimeCode` faz o teclado sugerir o código recebido por SMS ou e-mail.
struct OneTimeCodeField: View {
    @Binding var code: String

    var body: some View {
        TextField("000000", text: $code)
            .textContentType(.oneTimeCode)
            .keyboardType(.numberPad)
            .multilineTextAlignment(.center)
            .font(.custom(PlayFont.bold, size: 32, relativeTo: .title).monospacedDigit())
            .tracking(8)
            .frame(minHeight: 60)
            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .onChange(of: code) { _, newValue in
                let digits = String(newValue.filter(\.isNumber).prefix(6))
                if digits != newValue { code = digits }
            }
            .accessibilityLabel("Código de 6 dígitos")
    }
}
