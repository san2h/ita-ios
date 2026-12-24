import SwiftUI

@main
@MainActor
struct ItacareApp: App {
    @State private var environment: AppEnvironment

    init() {
        AppAppearance.configure()
        _environment = State(initialValue: AppEnvironment.live())
    }

    var body: some Scene {
        WindowGroup {
            rootView
                .environment(environment)
                .tint(Color.brand)
                .font(.play(.body))
                .preferredColorScheme(DebugLaunch.prefersLight ? .light : .dark)
                .task { environment.session.start() }
        }
    }

    @ViewBuilder
    private var rootView: some View {
        #if DEBUG
        if let screen = DebugLaunch.screen {
            DebugScreenHost(screen: screen)
        } else {
            AppShell()
        }
        #else
        AppShell()
        #endif
    }
}

/// Abas + folha de login + onboarding obrigatório após criar conta.
struct AppShell: View {
    @Environment(AppEnvironment.self) private var environment
    /// Boas-vindas já vistas neste aparelho (`WELCOME_KEY` do Android).
    @AppStorage("welcome.seen.v1") private var hasSeenWelcome = false

    private enum Intro: String, Identifiable {
        case welcome, onboarding
        var id: String { rawValue }
    }

    var body: some View {
        @Bindable var environment = environment

        RootTabView()
            .sheet(isPresented: $environment.isPresentingLogin, onDismiss: { environment.loginPath = [] }) {
                LoginView(model: LoginViewModel(auth: environment.auth), initialPath: environment.loginPath)
            }
            .fullScreenCover(item: introBinding) { intro in
                switch intro {
                case .welcome: WelcomeView { finishWelcome($0) }
                case .onboarding: OnboardingView()
                }
            }
            .onChange(of: environment.session.state) { _, newState in
                // Login concluído: fecha a folha (o SessionStore já atualizou o estado).
                if newState == .signedIn { environment.isPresentingLogin = false; hasSeenWelcome = true }
            }
    }

    /// Fecha as boas-vindas e, se for o caso, abre o login ou o cadastro.
    private func finishWelcome(_ choice: WelcomeView.Choice) {
        hasSeenWelcome = true
        guard choice != .visitor else { return }
        environment.loginPath = choice == .register ? [.register] : []
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            environment.isPresentingLogin = true
        }
    }

    /// Visitante na primeira abertura vê as boas-vindas; conta nova vê o resultado do cadastro.
    private var intro: Intro? {
        guard !environment.isPresentingLogin else { return nil }
        switch environment.session.state {
        case .loading: return nil
        case .signedOut: return hasSeenWelcome || DebugLaunch.initialTab != nil ? nil : .welcome
        case .signedIn: return environment.session.needsOnboarding ? .onboarding : nil
        }
    }

    private var introBinding: Binding<Intro?> {
        Binding(get: { intro }, set: { _ in })
    }
}
