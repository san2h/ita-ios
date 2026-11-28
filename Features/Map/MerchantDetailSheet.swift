import MapKit
import SwiftUI

/// Detalhe do comércio (equivalente ao cartão que sobe no mapa do app web).
struct MerchantDetailSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.openURL) private var openURL

    let merchant: Merchant
    let distanceText: String?
    /// Chamado quando o Check-in exige login: quem abriu a folha fecha esta e abre o login.
    let onRequestLogin: () -> Void

    @State private var showCheckInSoon = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                actions
                if let url = merchant.webPageURL {
                    Button {
                        openURL(url)
                    } label: {
                        Label("Ver página completa", systemImage: "safari")
                            .font(.play(.subheadline, bold: true))
                            .frame(maxWidth: .infinity)
                    }
                    .padding(.top, 2)
                }
            }
            .padding(20)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .alert("Check-in", isPresented: $showCheckInSoon) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("O check-in com QR Code e o XP chegam na próxima etapa do app.")
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 14) {
            MerchantLogo(merchant: merchant, emojiSize: 30)
                .frame(width: 72, height: 72)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(merchant.isPartner ? Color.partnerGold : Color.publicCyan, lineWidth: 2)
                )

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    badge(merchant.category ?? "Local", color: .publicCyan)
                    if merchant.isPartner {
                        badge("Destaque", color: .partnerGold)
                    }
                }
                Text(merchant.name)
                    .font(.play(.title3, bold: true))
                Text(merchant.address ?? "Itacaré, Bahia")
                    .font(.play(.subheadline))
                    .foregroundStyle(.secondary)
                if let distanceText {
                    Label("a \(distanceText) de você", systemImage: "location.fill")
                        .font(.play(.footnote))
                        .foregroundStyle(Color.brand)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var actions: some View {
        HStack(spacing: 12) {
            Button {
                openDirections()
            } label: {
                Label("Rota", systemImage: "location.north.line.fill")
                    .font(.play(.headline))
                    .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(merchant.coordinate == nil)

            Button {
                checkIn()
            } label: {
                Label("Check-in", systemImage: "qrcode.viewfinder")
            }
            .buttonStyle(.brandPrimary)
        }
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.play(.caption2, bold: true))
            .textCase(.uppercase)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.18), in: Capsule())
            .foregroundStyle(color)
    }

    private func openDirections() {
        guard let coordinate = merchant.coordinate else { return }
        let item = MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
        item.name = merchant.name
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDefault])
    }

    private func checkIn() {
        if environment.session.state == .signedIn {
            showCheckInSoon = true
        } else {
            onRequestLogin()
        }
    }
}
