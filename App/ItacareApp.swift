import SwiftUI

@main
struct ItacareApp: App {
    @State private var environment = AppEnvironment.live()

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(environment)
                .tint(Color.brand)
        }
    }
}
