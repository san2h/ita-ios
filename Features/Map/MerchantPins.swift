import SwiftUI

/// Logo do comércio com fallback para o emoji da categoria (nunca um círculo vazio).
struct MerchantLogo: View {
    let merchant: Merchant
    var emojiSize: CGFloat = 22

    var body: some View {
        if let url = merchant.resolvedLogoURL {
            AsyncImage(url: url) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFill()
                } else {
                    emoji // carregando ou falhou
                }
            }
        } else {
            emoji
        }
    }

    private var emoji: some View {
        Text(merchant.style.emoji)
            .font(.system(size: emojiSize))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(merchant.style.background)
    }
}

/// Pino do mapa. Regra herdada do web: parceiro ou categoria pública (praias, cultura, polícia,
/// postos) ganha o pino grande; os demais viram um ponto pequeno com o nome embaixo.
struct MerchantPin: View {
    let merchant: Merchant
    /// Nome dos pontos pequenos: escondido quando o mapa está afastado (em áreas densas vira um borrão).
    var showsName = true

    var body: some View {
        if merchant.usesLargePin {
            LargePin(merchant: merchant)
        } else {
            SmallDot(merchant: merchant, showsName: showsName)
        }
    }
}

/// Pino de 44×52 pt: logo circular, borda dourada (parceiro) ou ciano (público) e ponta embaixo.
private struct LargePin: View {
    let merchant: Merchant

    private var borderColor: Color { merchant.isPartner ? .partnerGold : .publicCyan }

    var body: some View {
        VStack(spacing: 0) {
            MerchantLogo(merchant: merchant, emojiSize: 20)
                .frame(width: 38, height: 38)
                .clipShape(Circle())
                .padding(3)
                .background(merchant.style.background, in: Circle())
                .overlay(Circle().strokeBorder(borderColor, lineWidth: 3))
                .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
            PinTip()
                .fill(borderColor)
                .frame(width: 12, height: 8)
        }
        .frame(width: 44, height: 52)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(merchant.name)
        .accessibilityHint("Abre os detalhes do local")
    }
}

/// Ponto de 14 pt na cor da categoria, com o nome logo abaixo.
private struct SmallDot: View {
    let merchant: Merchant
    let showsName: Bool

    var body: some View {
        VStack(spacing: 2) {
            Circle()
                .fill(merchant.style.border)
                .frame(width: 14, height: 14)
                .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
            if showsName {
                Text(merchant.name)
                    .font(.custom(PlayFont.bold, size: 9, relativeTo: .caption2))
                    .foregroundStyle(Color(.label))
                    .shadow(color: Color(.systemBackground), radius: 2)
                    .shadow(color: Color(.systemBackground), radius: 2)
                    .lineLimit(1)
                    .frame(maxWidth: 84)
            }
        }
        .padding(8) // área de toque maior que o ponto
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(merchant.name)
        .accessibilityHint("Abre os detalhes do local")
    }
}

private struct PinTip: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
