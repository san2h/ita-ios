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
            HomePlaceholderView()
        case .map:
            FeaturePlaceholderView(title: "Mapa", systemImage: "map",
                                   message: "Comércios, praias e pontos de Itacaré no MapKit.")
        case .guide:
            FeaturePlaceholderView(title: "Guia IA", systemImage: "sparkles",
                                   message: "Converse por texto ou voz com o guia da cidade.")
        case .premium:
            FeaturePlaceholderView(title: "+iTA Premium", systemImage: "crown",
                                   message: "Previsão de surf, alertas e mais.")
        case .profile:
            FeaturePlaceholderView(title: "Perfil", systemImage: "person.crop.circle",
                                   message: "Seu XP, check-ins e conta.")
        }
    }
}

#Preview {
    RootTabView()
        .environment(AppEnvironment.live())
}
