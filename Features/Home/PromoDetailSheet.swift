import SwiftUI

/// Detalhe da promoção (equivalente à página `/promo/:id` do web).
/// O resgate/pagamento fica desligado (`PromoRedeeming.isAvailable == false`): quando existir um fluxo real,
/// basta injetar outro `PromoRedeeming` no `AppEnvironment`, que o botão aparece.
struct PromoDetailSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss

    let promotion: Promotion
    @State private var isRedeeming = false
    @State private var redeemError: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                RemoteImage(urlString: promotion.imageURL) {
                    LinearGradient(colors: [Color.brand.opacity(0.4), Color.brandSecondary.opacity(0.4)], startPoint: .topLeading, endPoint: .bottomTrailing)
                        .overlay(Text("🏷️").font(.system(size: 54)))
                }
                .frame(height: 190)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

                if promotion.isUrgentAlert {
                    Label("Alerta relâmpago", systemImage: "bell.badge.fill")
                        .font(.play(.caption, bold: true))
                        .foregroundStyle(Color(hex: 0xB45309))
                }
                Text(promotion.title).font(.play(.title2, bold: true))
                if let merchant = promotion.merchantName {
                    Label(merchant, systemImage: "storefront.fill")
                        .font(.play(.subheadline)).foregroundStyle(.secondary)
                }
                if let description = promotion.description {
                    Text(description).font(.play(.body))
                }
                if let discount = promotion.discountValue {
                    row("Desconto", discount, symbol: "percent")
                }
                if let coupon = promotion.couponCode {
                    row("Cupom", coupon, symbol: "ticket.fill")
                }
                if let end = promotion.expirationDate {
                    HStack {
                        Label("Termina em", systemImage: "clock").font(.play(.subheadline)).foregroundStyle(.secondary)
                        Spacer()
                        CountdownText(until: end)
                    }
                }

                if environment.promoRedeemer.isAvailable {
                    Button {
                        Task { await redeem() }
                    } label: {
                        if isRedeeming { ProgressView() } else { Text("Resgatar") }
                    }
                    .buttonStyle(.brandPrimary)
                    .disabled(isRedeeming)
                    if let redeemError { InlineMessage(text: redeemError) }
                }
            }
            .padding(20)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func row(_ title: String, _ value: String, symbol: String) -> some View {
        HStack {
            Label(title, systemImage: symbol).font(.play(.subheadline)).foregroundStyle(.secondary)
            Spacer()
            Text(value).font(.play(.subheadline, bold: true)).foregroundStyle(Color.brand)
                .textSelection(.enabled)
        }
    }

    private func redeem() async {
        guard environment.requireAccount() else { return }
        isRedeeming = true
        redeemError = nil
        defer { isRedeeming = false }
        do {
            try await environment.promoRedeemer.redeem(promotion: promotion, amount: 0)
            dismiss()
        } catch {
            redeemError = "Não foi possível resgatar agora."
        }
    }
}
