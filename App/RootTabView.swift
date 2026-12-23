import SwiftUI

struct RootTabView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var environment = environment

        TabView(selection: $environment.selectedTab) {
            ForEach(AppTab.allCases) { tab in
                NavigationStack {
                    screen(for: tab)
                        .toolbar {
                            if tab != .guide, environment.session.userID != nil {
                                ToolbarItem(placement: .topBarTrailing) { NotificationBellButton() }
                            }
                        }
                }
                .tabItem { Label(tab.title, systemImage: tab.systemImage) }
                .tag(tab)
            }
        }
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
