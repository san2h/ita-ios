import AuthenticationServices
import SwiftUI

enum AuthDestination: Hashable {
    case register
    case forgotPassword
}

/// Login igual ao do Android (`Login.jsx`): e-mail/senha, celular, Google e, no iPhone, a Apple.
/// Aberto como folha quando uma ação exige conta.
struct LoginView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss
    @State private var model: LoginViewModel
    @State private var path: [AuthDestination]

    private let palette = FormPalette(scheme: .light)

    init(model: LoginViewModel, initialPath: [AuthDestination] = []) {
        _model = State(initialValue: model)
        _path = State(initialValue: initialPath)
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 14) {
                    AuthLogo()
                    AuthCard {
                        if let error = model.errorMessage { InlineMessage(text: error) }
                        switch model.step {
                        case .form: signInOptions
                        case .phoneCode: phoneCodeForm
                        }
                        NavigationLink(value: AuthDestination.register) {
                            (Text("Novo na comunidade? ").foregroundStyle(palette.support)
                                + Text("Crie sua conta agora").foregroundStyle(palette.link).font(.play(.footnote, bold: true)))
                                .font(.play(.footnote))
                                .frame(minHeight: 44)
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 32)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .background { AuthBackground() }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fechar") { dismiss() }.font(.play(.body)).tint(palette.link)
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
            .navigationDestination(for: AuthDestination.self) { destination in
                switch destination {
                case .register:
                    RegisterView(model: RegisterViewModel(auth: environment.auth))
                case .forgotPassword:
                    ForgotPasswordView(auth: environment.auth)
                }
            }
            .environment(\.colorScheme, .light)
        }
        .preferredColorScheme(.light)
        .tint(Color.brand)
    }

    // MARK: Opções de acesso

    @ViewBuilder
    private var signInOptions: some View {
        methodTabs

        switch model.method {
        case .email: emailForm
        case .phone where LoginViewModel.isPhoneLoginEnabled: phoneForm
        case .phone: phoneNotice
        }

        divider

        VStack(spacing: 10) {
            Button { Task { await model.signInWithGoogle() } } label: {
                HStack(spacing: 9) {
                    AppIcon("chrome", size: 18).foregroundStyle(Color(hex: 0xEF4444))
                    Text("Continuar com o Google").font(.play(.subheadline, bold: true)).foregroundStyle(palette.text)
                }
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(palette.line))
            }
            .buttonStyle(.plain)
            .disabled(model.isLoading)

            // A Apple exige esta opção quando há login do Google, com o mesmo destaque.
            SignInWithAppleButton(.continue) { request in
                model.prepareAppleRequest(request)
            } onCompletion: { result in
                Task { await model.handleAppleResult(result) }
            }
            .signInWithAppleButtonStyle(.black)
            .frame(height: 50)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }

        Text(LegalText.links(before: "Ao continuar, você concorda com os ", after: ".", linkColor: palette.link))
            .font(.play(.footnote))
            .foregroundStyle(palette.support)
            .tint(palette.link)
            .multilineTextAlignment(.center)
    }

    private var methodTabs: some View {
        HStack(spacing: 4) {
            ForEach(LoginViewModel.Method.allCases) { method in
                let isOn = model.method == method
                Button { model.select(method) } label: {
                    Text(method.rawValue)
                        .font(.play(.footnote, bold: true))
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .foregroundStyle(isOn ? .white : palette.support)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(isOn ? Color.brand : .clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .shadow(color: Color.brand.opacity(isOn ? 0.25 : 0), radius: 6, y: 4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Color(hex: 0xF1F5F9), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(palette.line))
    }

    private var divider: some View {
        HStack(spacing: 12) {
            palette.line.frame(height: 1)
            Text("OU ACESSE COM").font(.play(.caption2, bold: true)).foregroundStyle(palette.support).fixedSize()
            palette.line.frame(height: 1)
        }
    }

    @ViewBuilder
    private var emailForm: some View {
        IconField(icon: "mail") {
            TextField("", text: $model.email, prompt: Text("Seu e-mail").foregroundStyle(palette.placeholder))
                .textContentType(.username)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityLabel("Seu e-mail")
        }
        PasswordField(placeholder: "Sua senha", text: $model.password) { Task { await model.signInWithEmail() } }

        NavigationLink(value: AuthDestination.forgotPassword) {
            Text("Esqueci minha senha").font(.play(.footnote, bold: true)).foregroundStyle(palette.link)
                .frame(minHeight: 44).contentShape(Rectangle())
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.vertical, -10)

        Button { Task { await model.signInWithEmail() } } label: { loadingLabel("Entrar na Conta") }
            .buttonStyle(.brandPrimary)
            .disabled(!model.canSubmitEmail)
    }

    /// Mesmo aviso do Android enquanto o login por SMS está desligado.
    private var phoneNotice: some View {
        VStack(spacing: 6) {
            Text("Login por celular em desenvolvimento").font(.play(.subheadline, bold: true)).foregroundStyle(Color(hex: 0x92400E))
            Text("Por enquanto, use outra opção: entre com e-mail e senha, com o Google ou com a Apple.")
                .font(.play(.footnote)).foregroundStyle(Color(hex: 0x92400E))
            Button { model.select(.email) } label: {
                Text("Entrar com e-mail").font(.play(.footnote, bold: true)).foregroundStyle(Color(hex: 0x334155))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Color(hex: 0xF1F5F9), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.top, 6)
        }
        .multilineTextAlignment(.center)
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(Color(hex: 0xFFFBEB), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color(hex: 0xFCD34D)))
    }

    @ViewBuilder
    private var phoneForm: some View {
        IconField(icon: "phone") {
            TextField("", text: $model.phone, prompt: Text("DDD + número (ex.: 73999999999)").foregroundStyle(palette.placeholder))
                .textContentType(.telephoneNumber)
                .keyboardType(.phonePad)
                .accessibilityLabel("Celular com DDD")
        }
        Button { Task { await model.sendPhoneCode() } } label: { loadingLabel("Receber Código por SMS") }
            .buttonStyle(.brandPrimary)
            .disabled(!model.canSubmitPhone)
    }

    // MARK: Código do SMS

    @ViewBuilder
    private var phoneCodeForm: some View {
        VStack(spacing: 4) {
            Text("Digite o código enviado para").font(.play(.footnote)).foregroundStyle(palette.support)
            Text(model.phone).font(.play(.headline)).foregroundStyle(palette.link)
        }

        OneTimeCodeField(code: $model.code)

        Button { Task { await model.verifyPhoneCode() } } label: { loadingLabel("Verificar e Entrar") }
            .buttonStyle(.brandPrimary)
            .disabled(!model.canSubmitCode)

        Button("Voltar para opções de acesso") { model.backToForm() }
            .font(.play(.footnote))
            .tint(palette.support)
    }

    @ViewBuilder
    private func loadingLabel(_ title: String) -> some View {
        if model.isLoading { ProgressView().tint(.white) } else { Text(title) }
    }
}
