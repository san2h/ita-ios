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

    var body: some View {
        @Bindable var environment = environment

        RootTabView()
            .sheet(isPresented: $environment.isPresentingLogin) {
                LoginView(model: LoginViewModel(auth: environment.auth))
            }
            .fullScreenCover(isPresented: onboardingBinding) {
                OnboardingView()
            }
            .onChange(of: environment.session.state) { _, newState in
                // Login concluído: fecha a folha (o SessionStore já atualizou o estado).
                if newState == .signedIn { environment.isPresentingLogin = false }
            }
    }

    private var onboardingBinding: Binding<Bool> {
        Binding(
            get: {
                environment.session.state == .signedIn
                    && environment.session.needsOnboarding
                    && !environment.isPresentingLogin
            },
            set: { _ in }
        )
    }
}
