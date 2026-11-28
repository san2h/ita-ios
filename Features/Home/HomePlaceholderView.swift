import SwiftUI

/// Início provisório: valida identidade visual (marca, gradiente, tipografia) até a Home real.
struct HomePlaceholderView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("+iTACARÉ")
                        .font(.play(.largeTitle, bold: true))
                        .foregroundStyle(Color.brandGradient)
                    Text("Seu guia de Itacaré: praias, comércios, surf e comunidade.")
                        .font(.play(.subheadline))
                        .foregroundStyle(.secondary)
                }

                ForEach(previewCards, id: \.title) { card in
                    HStack(spacing: 14) {
                        Image(systemName: card.symbol)
                            .font(.title2)
                            .foregroundStyle(Color.brand)
                            .frame(width: 44, height: 44)
                            .background(Color.brand.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(card.title).font(.play(.headline))
                            Text(card.subtitle).font(.play(.footnote)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding()
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
                    .accessibilityElement(children: .combine)
                }
            }
            .padding()
        }
        .navigationTitle("Início")
        .toolbarTitleDisplayMode(.inline)
    }

    private let previewCards: [PreviewCard] = [
        PreviewCard(title: "Explorar o mapa", subtitle: "Comércios e praias perto de você", symbol: "map"),
        PreviewCard(title: "Guia IA", subtitle: "Pergunte qualquer coisa sobre a cidade", symbol: "sparkles"),
        PreviewCard(title: "Previsão de surf", subtitle: "8 picos, 7 dias, tábua de marés", symbol: "water.waves"),
    ]
}

private struct PreviewCard {
    let title: String
    let subtitle: String
    let symbol: String
}

#Preview {
    NavigationStack { HomePlaceholderView() }
}
