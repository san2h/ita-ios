import Foundation
import Observation

/// Estado do Painel/Perfil. Cada bloco carrega de forma independente: se o extrato falhar, o resto continua.
@MainActor
@Observable
final class ProfileViewModel {
    private(set) var profile: UserProfile?
    private(set) var transactions: [ItacoinTransaction] = []
    private(set) var stats = SocialStats()
    private(set) var requests: [FriendRequest] = []
    private(set) var isLoading = false
    private(set) var isSaving = false
    /// Mensagem curta para o aviso (toast/alert) depois de uma ação.
    var notice: String?

    private let repository: ProfileRepository
    private var userID: String?
    private var fallbackName = "Explorador"

    init(repository: ProfileRepository) {
        self.repository = repository
    }

    // MARK: Derivados

    var displayName: String {
        let name = profile?.fullName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? fallbackName : name
    }

    var xp: Int { profile?.xp ?? 0 }
    var level: XPLevel { XPLevel.level(for: xp) }
    var nextLevel: XPLevel? { XPLevel.next(after: xp) }
    var levelProgress: Double { XPLevel.progress(for: xp) }
    var xpToNextLevel: Int? { nextLevel.map { $0.min - xp } }
    var balance: Int { profile?.itacoins ?? 0 }
    var isVerified: Bool { profile?.isVerified ?? false }
    var verificationRequested: Bool { profile?.verificationRequested ?? false }
    var canRequestVerification: Bool { !isVerified && !verificationRequested }
    var inviteCode: String { InviteLink.code(forName: displayName) }
    var inviteMessage: String { InviteLink.message(code: inviteCode) }
    var shortID: String { String((userID ?? profile?.id ?? "").prefix(8)).uppercased() }

    var friendQRText: String? {
        guard let id = userID ?? profile?.id, !id.isEmpty else { return nil }
        return InviteLink.url(for: id).absoluteString
    }

    // MARK: Carga

    /// `fallbackName`: nome vindo da conta (e-mail/telefone) enquanto o perfil não tem `full_name`.
    func load(userID: String, fallbackName: String? = nil) async {
        self.userID = userID.lowercased()
        if let fallbackName, !fallbackName.isEmpty { self.fallbackName = fallbackName }
        isLoading = true
        defer { isLoading = false }

        async let profileResult = capture { try await self.repository.profile(userID: userID) }
        async let transactionsResult = capture { try await self.repository.transactions(userID: userID) }
        async let statsResult = capture { try await self.repository.socialStats(userID: userID) }
        async let requestsResult = capture { try await self.repository.pendingRequests(userID: userID) }
        let (loadedProfile, loadedTransactions, loadedStats, loadedRequests) =
            await (profileResult, transactionsResult, statsResult, requestsResult)

        if case let .success(value) = loadedProfile, let value { profile = value }
        if case let .success(value) = loadedTransactions { transactions = value }
        if case let .success(value) = loadedStats { stats = value }
        if case let .success(value) = loadedRequests { requests = value }

        await ensureInviteCode()
    }

    /// Dados prontos (prints e testes).
    func apply(profile: UserProfile?, transactions: [ItacoinTransaction], stats: SocialStats, requests: [FriendRequest]) {
        self.profile = profile
        self.userID = profile?.id.lowercased()
        self.transactions = transactions
        self.stats = stats
        self.requests = requests
    }

    private func capture<T>(_ work: @escaping () async throws -> T) async -> Result<T, Error> {
        do { return .success(try await work()) } catch { return .failure(error) }
    }

    /// Grava `invite_code` uma vez (o web faz isso ao tocar em "Convidar"; aqui é silencioso e opcional).
    private func ensureInviteCode() async {
        // `code` é lido antes de qualquer escrita em `profile` (o lado direito de `profile?.x = …` leria `profile`
        // com o setter já aberto, o que é uma violação de exclusividade).
        let code = inviteCode
        guard let userID, profile != nil, profile?.inviteCode != code else { return }
        if (try? await repository.setInviteCode(userID: userID, code: code)) != nil {
            profile?.inviteCode = code
        }
    }

    // MARK: Ações

    func edits() -> ProfileEdits { ProfileEdits(profile: profile, fallbackName: displayName) }

    @discardableResult
    func save(_ edits: ProfileEdits) async -> Bool {
        guard let userID else { return false }
        guard edits.isValid else { notice = "Nickname inválido!"; return false }
        isSaving = true
        defer { isSaving = false }
        do {
            try await repository.save(userID: userID, edits: edits)
            let clean = edits.trimmed
            profile?.fullName = clean.fullName
            profile?.bio = clean.bio
            profile?.instagram = clean.instagram
            profile?.facebook = clean.facebook
            profile?.xLink = clean.xLink
            profile?.threads = clean.threads
            profile?.linkedin = clean.linkedin
            profile?.chessUsername = clean.chessUsername
            notice = "Perfil salvo!"
            return true
        } catch {
            notice = "Não foi possível salvar. Tente de novo."
            return false
        }
    }

    func setAvatar(jpeg: Data) async {
        guard let userID else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            let url = try await repository.uploadAvatar(userID: userID, jpeg: jpeg)
            profile?.avatarURL = url
            notice = "Foto atualizada!"
        } catch {
            notice = "Não foi possível enviar a foto."
        }
    }

    func requestVerification() async {
        guard let userID else { return }
        guard !verificationRequested else { notice = "Já está em análise!"; return }
        do {
            try await repository.requestVerification(userID: userID)
            profile?.verificationRequested = true
            notice = "Solicitação enviada!"
        } catch {
            notice = "Não foi possível enviar a solicitação."
        }
    }

    func respond(to request: FriendRequest, accept: Bool) async {
        do {
            try await repository.respond(toRequest: request.id, accept: accept)
            requests.removeAll { $0.id == request.id }
            if accept { stats.friends += 1 }
        } catch {
            notice = "Não foi possível responder ao pedido."
        }
    }

    /// QR lido: valida, não deixa conectar consigo mesmo e chama a RPC (como o `InviteHandler.jsx`).
    func connect(scanned raw: String) async {
        guard let userID else { return }
        guard let ownerID = InviteLink.userID(fromScanned: raw) else {
            notice = "Esse QR Code não é de um perfil +iTA."
            return
        }
        guard ownerID != userID.lowercased() else {
            notice = "Você não pode se conectar com você mesmo!"
            return
        }
        do {
            let result = try await repository.connect(scannerID: userID, ownerID: ownerID)
            notice = result.message
            if result.success {
                stats.friends += 1
                if let refreshed = try? await repository.profile(userID: userID) { profile = refreshed }
            }
        } catch {
            notice = "Falha ao processar conexão."
        }
    }
}
