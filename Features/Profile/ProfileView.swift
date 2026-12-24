import PhotosUI
import SwiftUI

/// Painel do usuário (aba Perfil): identidade + QR "Meu ID", Itacoins, XP, convites e conta/privacidade.
/// Equivale ao `Dashboard.jsx` do web. Admin e painel do lojista continuam só na web.
struct ProfileView: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var isSigningOut = false
    @State private var isEditing = false
    @State private var isShowingHistory = false
    @State private var isScanning = false
    @State private var isShowingWeb = false
    @State private var isShowingAdmin = false
    @State private var isShowingShortcuts = false
    @State private var isShowingLoyalty = false
    @State private var avatarItem: PhotosPickerItem?

    /// Injetável para os prints; por padrão usa o do `AppEnvironment`.
    var injectedModel: ProfileViewModel?
    var injectedWeb: FriendWebViewModel?
    /// Só para os prints do CI: abre rolado até o fim, para fotografar "Conta e privacidade".
    var startsAtBottom = false

    private var session: SessionStore { environment.session }
    private var model: ProfileViewModel { injectedModel ?? environment.profile }

    var body: some View {
        Group {
            switch session.state {
            case .loading: ProgressView()
            case .signedOut: signedOut
            case .signedIn: signedIn
            }
        }
        .nightBackground()
        .navigationTitle("Painel")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if session.state == .signedOut, environment.aiConsent.isGranted {
                Button("Revogar consentimento do Guia IA") { environment.aiConsent.revoke() }
                    .font(.play(.footnote))
                    .padding(.vertical, 10)
            }
        }
    }

    // MARK: Visitante

    private var signedOut: some View {
        ContentUnavailableView {
            Label("Entre na sua conta", systemImage: "person.crop.circle")
                .font(.play(.title2, bold: true))
        } description: {
            Text("Faça check-in nos comércios, acumule XP e acesse o +iTA Premium.")
                .font(.play(.body))
        } actions: {
            Button("Entrar ou criar conta") { environment.isPresentingLogin = true }
                .buttonStyle(.brandPrimary)
                .fixedSize()
        }
    }

    // MARK: Logado

    private var signedIn: some View {
        @Bindable var model = model
        return ScrollView {
            VStack(spacing: 16) {
                IdentityCard(model: model, isPremium: session.isPremium, role: session.userType,
                             onEdit: { isEditing = true }, avatarItem: $avatarItem)

                if !session.isPremium { premiumBanner }

                FriendQRCard(model: model) { isScanning = true }

                Button { isShowingWeb = true } label: {
                    Label("Teia de amigos", systemImage: "point.3.connected.trianglepath.dotted")
                        .font(.play(.body, bold: true)).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)

                if !model.requests.isEmpty {
                    FriendRequestsCard(requests: model.requests) { request, accept in
                        Task { await model.respond(to: request, accept: accept) }
                    }
                }

                ItacoinCard(balance: model.balance, hasHistory: !model.transactions.isEmpty) { isShowingHistory = true }

                LevelJourneyCard(xp: model.xp)

                actionsRow

                VStack(spacing: 10) {
                    menuRow("Fidelidade", icon: "gift") { isShowingLoyalty = true }
                    menuRow("Atalhos da Home", icon: "layout-dashboard") { isShowingShortcuts = true }
                }

                privacySection

                if session.userType == "admin" {
                    Button { isShowingAdmin = true } label: {
                        Label("Painel administrativo", systemImage: "shield.lefthalf.filled")
                            .font(.play(.body, bold: true)).frame(maxWidth: .infinity, alignment: .leading).padding(14)
                            .background(Color.surface, in: RoundedRectangle(cornerRadius: 16))
                    }.buttonStyle(.plain)
                }

                AccountSection()

                Button(role: .destructive) {
                    Task { await signOut() }
                } label: {
                    Group {
                        if isSigningOut { ProgressView() } else { Text("Sair da conta") }
                    }
                    .font(.play(.body, bold: true))
                    .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .tint(.red)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .defaultScrollAnchor(startsAtBottom ? .bottom : .top)
        .task(id: session.userID) {
            guard let id = session.userID else { return }
            await model.load(userID: id.uuidString.lowercased(), fallbackName: session.accountName)
        }
        .refreshable {
            if let id = session.userID { await model.load(userID: id.uuidString.lowercased()) }
        }
        .sheet(isPresented: $isShowingShortcuts) { HomeShortcutsSheet(store: environment.shortcuts) }
        .fullScreenCover(isPresented: $isShowingLoyalty) { StandaloneContainer(screen: .loyalty) }
        .sheet(isPresented: $isEditing) { EditProfileSheet(model: model) }
        .fullScreenCover(isPresented: $isShowingAdmin) {
            AdminView(model: environment.admin, events: environment.events, atitude: environment.atitude, content: environment.adminContent, business: environment.adminBusiness)
        }
        .fullScreenCover(isPresented: $isShowingWeb) {
            FriendWebView(model: injectedWeb ?? FriendWebViewModel(loader: SupabaseFriendWebRepository(client: environment.supabase)),
                          meName: model.displayName, meAvatar: model.profile?.avatarURL.flatMap(URL.init(string:)), meXP: model.xp)
        }
        .sheet(isPresented: $isShowingHistory) { ItacoinHistorySheet(transactions: model.transactions, balance: model.balance) }
        .fullScreenCover(isPresented: $isScanning) {
            FriendQRScannerSheet { value in
                isScanning = false
                Task { await model.connect(scanned: value) }
            }
        }
        .alert("+iTA", isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.notice ?? "")
        }
        .onChange(of: avatarItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let jpeg = AvatarImage.jpeg(from: data) {
                    await model.setAvatar(jpeg: jpeg)
                }
                avatarItem = nil
            }
        }
    }

    private func menuRow(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                AppIcon(icon, size: 22).foregroundStyle(Color.publicCyan)
                Text(title).font(.play(.body, bold: true))
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 54)
            .background(Color.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var premiumBanner: some View {
        Button { environment.selectedTab = .premium } label: {
            HStack(spacing: 12) {
                Image(systemName: "crown.fill").font(.title2)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Seja +iTA Premium").font(.play(.headline, bold: true))
                    Text("Libere o bônus de convites e o dobro de XP!").font(.play(.caption))
                }
                Spacer()
                Image(systemName: "chevron.right")
            }
            .foregroundStyle(Color(hex: 0x050B14))
            .padding(16)
            .background(LinearGradient(colors: [Color.partnerGold, Color(hex: 0xF59E0B)], startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var actionsRow: some View {
        @Bindable var model = model
        return HStack(spacing: 12) {
            Button {
                Task { await model.requestVerification() }
            } label: {
                ActionTile(symbol: model.isVerified ? "checkmark.seal.fill" : "checkmark.seal",
                           title: model.isVerified ? "Verificado" : (model.verificationRequested ? "Em análise" : "Verificar perfil"),
                           colors: [Color.brandSecondary, Color.brandSecondary.opacity(0.7)])
            }
            .buttonStyle(.plain)
            .disabled(!model.canRequestVerification)

            ShareLink(item: model.inviteMessage) {
                ActionTile(symbol: "person.badge.plus", title: "Convidar amigos",
                           colors: [Color(hex: 0x25D366), Color(hex: 0x128C7E)])
            }
            .buttonStyle(.plain)
        }
    }

    /// Permite desfazer o consentimento de IA de terceiros dado no Guia IA (a aba volta a pedir o aceite).
    @ViewBuilder
    private var privacySection: some View {
        if environment.aiConsent.isGranted {
            VStack(alignment: .leading, spacing: 8) {
                Button("Revogar consentimento do Guia IA") { environment.aiConsent.revoke() }
                    .font(.play(.body))
                Text("O Guia IA envia suas mensagens a provedores de IA de terceiros. Ao revogar, ele volta a pedir sua permissão antes de funcionar.")
                    .font(.play(.footnote))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardStyle()
        }
    }

    private func signOut() async {
        isSigningOut = true
        defer { isSigningOut = false }
        try? await environment.auth.signOut()
    }
}

/// Reduz e comprime a foto escolhida antes do envio (avatar quadrado de até 1024 px).
enum AvatarImage {
    static func jpeg(from data: Data, maxSide: CGFloat = 1024) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let longest = max(image.size.width, image.size.height)
        let ratio = longest > maxSide ? maxSide / longest : 1
        let size = CGSize(width: image.size.width * ratio, height: image.size.height * ratio)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.jpegData(withCompressionQuality: 0.8) { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
    }
}
