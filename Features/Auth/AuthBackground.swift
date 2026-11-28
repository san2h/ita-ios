import SwiftUI

/// Fundo escuro da marca para as telas de autenticação (equivalente ao fundo do farol no app web).
struct AuthBackground: View {
    var body: some View {
        ZStack {
            Color(hex: 0x030712)
            RadialGradient(
                colors: [Color.brand.opacity(0.35), .clear],
                center: .topLeading, startRadius: 20, endRadius: 420
            )
            RadialGradient(
                colors: [Color.brandSecondary.opacity(0.30), .clear],
                center: .bottomTrailing, startRadius: 20, endRadius: 460
            )
        }
        .ignoresSafeArea()
    }
}

/// Logo +iTACARÉ usado no topo das telas de autenticação.
struct AuthLogo: View {
    var body: some View {
        Image("Logo")
            .resizable()
            .scaledToFit()
            .frame(maxWidth: 220)
            .accessibilityLabel("+iTACARÉ")
    }
}

/// Cartão translúcido que agrupa o formulário.
struct AuthCard<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 16, content: content)
            .padding(20)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .strokeBorder(.white.opacity(0.10))
            )
    }
}
