import SwiftUI

struct RootTabView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.scenePhase) private var scenePhase
    /// Com o teclado aberto a barra some (como a barra nativa, que fica atrás dele).
    @State private var isKeyboardVisible = false

    var body: some View {
        @Bindable var environment = environment

        VStack(spacing: 0) {
            TabView(selection: $environment.selectedTab) {
                ForEach(AppTab.allCases) { tab in
                    NavigationStack {
                        screen(for: tab)
                            .toolbar {
                                if tab != .guide, tab != .home, environment.session.userID != nil {
                                    ToolbarItem(placement: .topBarTrailing) { NotificationBellButton() }
                                }
                            }
                    }
                    .toolbar(.hidden, for: .tabBar)
                    .tag(tab)
                }
            }
            if !isKeyboardVisible {
                MainTabBar(selection: $environment.selectedTab, isPremium: environment.session.isPremium)
            }
        }
        .background(Color.night.ignoresSafeArea())
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in isKeyboardVisible = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in isKeyboardVisible = false }
        .task(id: environment.session.userID) {
            while !Task.isCancelled {
                await environment.refreshNotifications()
                try? await Task.sleep(for: .seconds(60))
            }
        }
        .onChange(of: environment.session.userID) { _, _ in environment.loyalty.reset() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await environment.refreshNotifications() } }
        }
    }

    @ViewBuilder
    private func screen(for tab: AppTab) -> some View {
        switch tab {
        case .home:
            HomeView(model: environment.home)
        case .map:
            MapScreen(model: MapViewModel(repository: environment.merchants))
        case .guide:
            GuideScreen()
        case .premium:
            PremiumView()
        case .profile:
            ProfileView()
        }
    }
}

#Preview {
    RootTabView()
        .environment(AppEnvironment.live())
}
