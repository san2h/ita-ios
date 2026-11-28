import SwiftUI

/// Tela provisória para abas ainda em construção.
struct FeaturePlaceholderView: View {
    let title: String
    let systemImage: String
    let message: String

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: systemImage)
        } description: {
            Text(message)
        } actions: {
            Text("Em construção")
                .font(.footnote.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.brand.opacity(0.15), in: Capsule())
                .foregroundStyle(Color.brand)
        }
        .navigationTitle(title)
    }
}

#Preview {
    NavigationStack {
        FeaturePlaceholderView(title: "Mapa", systemImage: "map", message: "Em breve.")
    }
}
