import SwiftUI

struct RootTabView: View {
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        @Bindable var environment = environment

        TabView(selection: $environment.selectedTab) {
            ForEach(AppTab.allCases) { tab in
                NavigationStack {
                    screen(for: tab)
                }
                .tabItem { Label(tab.title, systemImage: tab.systemImage) }
                .tag(tab)
            }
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
