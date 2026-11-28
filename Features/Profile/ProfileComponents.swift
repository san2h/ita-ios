import PhotosUI
import SwiftUI

extension View {
    /// Cartão padrão do Painel (fundo secundário do sistema, cantos grandes).
    func cardStyle() -> some View {
        padding(16)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

struct CardTitle: View {
    let text: String
    let symbol: String
    var tint: Color = .brand

    var body: some View {
        Label(text.uppercased(), systemImage: symbol)
            .font(.play(.footnote, bold: true))
            .foregroundStyle(tint)
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: Identidade

struct IdentityCard: View {
    let model: ProfileViewModel
    let isPremium: Bool
    let role: String?
    let onEdit: () -> Void
    @Binding var avatarItem: PhotosPickerItem?

    private var roleBadge: (text: String, color: Color) {
        switch role {
        case "admin": ("Administrador", .red)
        case "comerciante", "comerciante_premium", "premium_comercio": ("Comerciante", .brandTeal)
        default:
            isPremium ? ("Membro VIP", .partnerGold) : (model.level.name, Color(hex: model.level.colorHex))
        }
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                PhotosPicker(selection: $avatarItem, matching: .images) {
                    avatar
                }
                .accessibilityLabel("Trocar foto do perfil")

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(model.displayName)
                            .font(.play(.title3, bold: true))
                            .lineLimit(2)
                        if model.isVerified {
                            Image(systemName: "checkmark.seal.fill").foregroundStyle(Color.brandSecondary)
                                .accessibilityLabel("Perfil verificado")
                        }
                    }
                    Text(roleBadge.text)
                        .font(.play(.caption, bold: true))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(roleBadge.color.opacity(0.18), in: Capsule())
                        .foregroundStyle(roleBadge.color)
                    Text("ID #\(model.shortID)")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Button(action: onEdit) {
                    Image(systemName: "pencil")
                        .frame(width: 44, height: 44)
                        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .accessibilityLabel("Editar perfil")
            }

            if let bio = model.profile?.bio, !bio.isEmpty {
                Text(bio).font(.play(.subheadline)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack {
                stat(model.stats.friends, "Conexões")
                stat(model.stats.followers, "Seguidores")
                stat(model.stats.following, "Seguindo")
            }
            .padding(.top, 4)
        }
        .cardStyle()
    }

    private var avatar: some View {
        RemoteImage(urlString: model.profile?.avatarURL) {
            ZStack {
                Color.brand.opacity(0.18)
                Text(String(model.displayName.prefix(1)).uppercased())
                    .font(.play(.largeTitle, bold: true))
                    .foregroundStyle(Color.brand)
            }
        }
        .frame(width: 76, height: 76)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(alignment: .bottomTrailing) {
            Image(systemName: "camera.fill")
                .font(.caption2)
                .foregroundStyle(.white)
                .padding(5)
                .background(Color.brand, in: Circle())
                .offset(x: 4, y: 4)
        }
    }

    private func stat(_ value: Int, _ title: String) -> some View {
        VStack(spacing: 2) {
            Text("\(value)").font(.play(.title3, bold: true)).foregroundStyle(Color.brandSecondary)
            Text(title).font(.play(.caption)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

// MARK: QR "Meu ID" (conectar com amigos na rua)

struct FriendQRCard: View {
    let model: ProfileViewModel
    let onScan: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            CardTitle(text: "Meu ID +iTA", symbol: "qrcode", tint: .brandSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let text = model.friendQRText {
                QRCodeView(text: text, size: 180, label: "QR Code do meu perfil")
            }
            Text("Mostre este QR Code para conectar com amigos na rua!")
                .font(.play(.footnote))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button(action: onScan) {
                Label("Escanear QR de um amigo", systemImage: "qrcode.viewfinder")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.brandPrimary)
        }
        .cardStyle()
    }
}

struct FriendRequestsCard: View {
    let requests: [FriendRequest]
    let onRespond: (FriendRequest, Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardTitle(text: "Pedidos de amizade", symbol: "person.2.fill", tint: .brandSecondary)
            ForEach(requests) { request in
                HStack(spacing: 12) {
                    RemoteImage(urlString: request.avatarURL) {
                        Color.brandSecondary.opacity(0.2).overlay(Image(systemName: "person.fill").foregroundStyle(Color.brandSecondary))
                    }
                    .frame(width: 40, height: 40)
                    .clipShape(Circle())
                    Text(request.name).font(.play(.body, bold: true)).lineLimit(1)
                    Spacer()
                    Button("Aceitar") { onRespond(request, true) }
                        .buttonStyle(.borderedProminent)
                        .tint(.brandSecondary)
                    Button { onRespond(request, false) } label: { Image(systemName: "xmark") }
                        .buttonStyle(.bordered)
                        .accessibilityLabel("Recusar pedido de \(request.name)")
                }
            }
        }
        .cardStyle()
    }
}

// MARK: Itacoins e XP

struct ItacoinCard: View {
    let balance: Int
    let hasHistory: Bool
    let onHistory: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(text: "Carteira Itacoin", symbol: "bitcoinsign.circle.fill", tint: .partnerGold)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(balance)").font(.system(size: 40, weight: .heavy, design: .rounded))
                Text("Itacoins").font(.play(.subheadline)).foregroundStyle(.secondary)
            }
            // Doação ("retirar de circulação") e pagamentos ficam de fora até existir fluxo no iOS.
            Button(action: onHistory) {
                Label("Ver extrato", systemImage: "list.bullet.rectangle")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(!hasHistory)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }
}

struct LevelJourneyCard: View {
    let xp: Int

    var body: some View {
        let level = XPLevel.level(for: xp)
        let next = XPLevel.next(after: xp)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                CardTitle(text: "Jornada de nível", symbol: "trophy.fill", tint: .partnerGold)
                Spacer()
                if let next {
                    Text("Faltam \(next.min - xp) XP").font(.play(.caption, bold: true)).foregroundStyle(Color.brand)
                } else {
                    Text("Nível máximo 🏆").font(.play(.caption, bold: true)).foregroundStyle(Color.partnerGold)
                }
            }
            HStack {
                Text("\(level.emoji) \(level.name)").font(.play(.headline, bold: true))
                Spacer()
                Text("\(xp) XP").font(.play(.headline, bold: true)).foregroundStyle(Color(hex: level.colorHex))
            }
            ProgressView(value: XPLevel.progress(for: xp))
                .tint(Color(hex: level.colorHex))
                .accessibilityLabel("Progresso até o próximo nível")
            HStack(spacing: 0) {
                ForEach(XPLevel.all) { item in
                    VStack(spacing: 2) {
                        Text(item.emoji).font(.title3).opacity(xp >= item.min ? 1 : 0.35)
                        Text(item.name).font(.system(size: 9, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                            .foregroundStyle(item.id == level.id ? Color.primary : Color.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .cardStyle()
    }
}

struct ActionTile: View {
    let symbol: String
    let title: String
    let colors: [Color]

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.title2)
            Text(title).font(.play(.footnote, bold: true)).multilineTextAlignment(.center)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, minHeight: 76)
        .padding(.vertical, 6)
        .background(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

// MARK: Baixe o App (QR de compartilhamento)

/// Mostra o QR do link de download. O link aponta para uma página que redireciona pelo aparelho
/// (App Store/TestFlight no iPhone, APK no Android), então o mesmo QR vale para todo mundo.
struct DownloadAppCard: View {
    @State private var copied = false

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "iphone.gen3.radiowaves.left.and.right")
                    .font(.title2)
                    .foregroundStyle(Color.brandSecondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Baixe o App +iTA").font(.play(.headline, bold: true))
                    Text("Leve Itacaré no bolso").font(.play(.caption)).foregroundStyle(.secondary)
                }
                Spacer()
            }
            QRCodeView(text: AppConfig.appDownloadURL.absoluteString, size: 170, label: "QR Code para baixar o app")
            Text("Compartilhe o QR Code com +iTACARÉ e convide a galera!")
                .font(.play(.footnote))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            HStack(spacing: 10) {
                ShareLink(item: AppConfig.appDownloadURL, message: Text("Baixe o +iTACARÉ e conheça Itacaré!")) {
                    Label("Compartilhar", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                }
                .buttonStyle(.brandPrimary)
                Button {
                    UIPasteboard.general.string = AppConfig.appDownloadURL.absoluteString
                    copied = true
                    Task { try? await Task.sleep(for: .seconds(2)); copied = false }
                } label: {
                    Label(copied ? "Copiado" : "Copiar link", systemImage: copied ? "checkmark" : "link")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
        .cardStyle()
    }
}
