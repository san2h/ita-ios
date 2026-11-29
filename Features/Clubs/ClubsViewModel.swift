import Foundation
import Observation

/// Lista de clubes e entrada neles. Cada clube aberto ganha um `ClubDetailViewModel`.
@MainActor
@Observable
final class ClubsViewModel {
    enum LoadState: Equatable { case idle, loading, loaded, failed }
    private(set) var errorDetail: String?

    private(set) var clubs: [Club] = []
    private(set) var myClubIDs: Set<String> = []
    private(set) var state: LoadState = .idle
    private(set) var joiningClubID: String?
    var notice: String?

    let repository: ClubRepository
    let moderation: ModerationRepository
    let xp: XPAwarding
    let payer: ClubPaying

    init(repository: ClubRepository, moderation: ModerationRepository, xp: XPAwarding, payer: ClubPaying = UnavailableClubPayer()) {
        self.repository = repository
        self.moderation = moderation
        self.xp = xp
        self.payer = payer
    }

    func isMember(_ club: Club) -> Bool { myClubIDs.contains(club.id) }

    /// Meus clubes primeiro; dentro de cada grupo, por nome (já vem ordenado do servidor).
    var sortedClubs: [Club] {
        clubs.filter(isMember) + clubs.filter { !isMember($0) }
    }

    func load(userID: String?) async {
        if clubs.isEmpty { state = .loading }
        async let list = capture { try await self.repository.clubs() }
        async let mine = capture { () -> Set<String> in
            guard let userID else { return [] }
            return try await self.repository.myClubIDs(userID: userID)
        }
        let (loadedClubs, loadedMine) = await (list, mine)
        switch loadedClubs {
        case let .success(value):
            clubs = value
            errorDetail = nil
            state = .loaded
        case let .failure(error):
            errorDetail = ErrorDetail.text(error)
            state = clubs.isEmpty ? .failed : .loaded
        }
        if case let .success(value) = loadedMine { myClubIDs = value }
    }

    func detail(for club: Club, userID: String) -> ClubDetailViewModel {
        ClubDetailViewModel(club: club, userID: userID, parent: self)
    }

    /// Entrar no clube. Pago fica bloqueado sem pagamento real; lotado não entra; XP vem do servidor.
    @discardableResult
    func join(_ club: Club, userID: String) async -> Bool {
        guard !isMember(club), joiningClubID == nil else { return false }
        if club.isPaid && !payer.isAvailable {
            notice = "Clubes pagos chegam em breve ao app."
            return false
        }
        joiningClubID = club.id
        defer { joiningClubID = nil }
        do {
            if let limit = club.memberLimit, try await repository.memberCount(clubID: club.id) >= limit {
                notice = "Este clube está lotado."
                return false
            }
            if club.isPaid { try await payer.pay(for: club) }
            try await repository.join(clubID: club.id, userID: userID)
        } catch {
            notice = "Não foi possível entrar no clube. Tente de novo."
            return false
        }
        myClubIDs.insert(club.id)
        let award = await xp.award(action: "JOIN_CLUB", reference: club.id)
        notice = award.awarded ? "Parabéns! Você entrou no clube. +\(award.amount) XP" : "Você entrou no clube!"
        return true
    }

    private func capture<T>(_ work: @escaping () async throws -> T) async -> Result<T, Error> {
        do { return .success(try await work()) } catch { return .failure(error) }
    }
}

/// Dentro de um clube: info, chat, membros e galeria. Conteúdo de usuários bloqueados é filtrado aqui.
@MainActor
@Observable
final class ClubDetailViewModel {
    enum Tab: String, CaseIterable, Identifiable {
        case info = "Info", chat = "Chat", members = "Membros", gallery = "Galeria"
        var id: String { rawValue }
    }

    let club: Club
    let userID: String
    var tab: Tab = .info
    var draft = ""
    var notice: String?
    private(set) var isSending = false
    private(set) var isUploading = false
    private(set) var isLoading = false
    private var allMessages: [ClubMessage] = []
    private var allMembers: [ClubMember] = []
    private var allPhotos: [ClubPhoto] = []
    private(set) var blocked: Set<String> = []

    static let maxMessageLength = 1000

    private let parent: ClubsViewModel

    init(club: Club, userID: String, parent: ClubsViewModel) {
        self.club = club
        self.userID = userID.lowercased()
        self.parent = parent
    }

    var isMember: Bool { parent.isMember(club) }
    var isJoining: Bool { parent.joiningClubID == club.id }

    /// Aba de chat/membros/galeria só para quem entrou.
    var availableTabs: [Tab] { isMember ? Tab.allCases : [.info] }

    var messages: [ClubMessage] { allMessages.filter { !blocked.contains($0.userID) } }
    var members: [ClubMember] { allMembers.filter { !blocked.contains($0.userID) } }
    var photos: [ClubPhoto] { allPhotos.filter { !blocked.contains($0.userID) } }

    var canSend: Bool {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        return !text.isEmpty && text.count <= Self.maxMessageLength && !isSending
    }

    // MARK: Carga

    func loadBlocked() async {
        if let ids = try? await parent.moderation.blockedUserIDs(userID: userID) { blocked = ids }
    }

    func refresh() async {
        await loadBlocked()
        switch tab {
        case .info: break
        case .chat: await loadMessages()
        case .members: await loadMembers()
        case .gallery: await loadPhotos()
        }
    }

    func loadMessages() async {
        if let value = try? await parent.repository.messages(clubID: club.id) { allMessages = value }
    }

    func loadMembers() async {
        if let value = try? await parent.repository.members(clubID: club.id) { allMembers = value }
    }

    func loadPhotos() async {
        if let value = try? await parent.repository.photos(clubID: club.id) { allPhotos = value }
    }

    // MARK: Ações

    func join() async {
        if await parent.join(club, userID: userID) { tab = .chat }
        notice = parent.notice
        parent.notice = nil
    }

    func send() async {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canSend else { return }
        isSending = true
        defer { isSending = false }
        do {
            try await parent.repository.send(clubID: club.id, userID: userID, content: text)
            draft = ""
            await loadMessages()
        } catch {
            notice = "Não foi possível enviar a mensagem."
        }
    }

    func upload(jpeg: Data) async {
        isUploading = true
        defer { isUploading = false }
        do {
            try await parent.repository.uploadPhoto(clubID: club.id, userID: userID, jpeg: jpeg)
            notice = "Foto adicionada à galeria!"
            await loadPhotos()
        } catch {
            notice = "Não foi possível enviar a foto."
        }
    }

    func report(_ target: ReportTarget, reason: ReportReason) async {
        do {
            try await parent.moderation.report(userID: userID, target: target, reason: reason)
            notice = "Denúncia enviada. Obrigado por ajudar a manter o +iTA seguro."
        } catch {
            notice = "Não foi possível enviar a denúncia agora."
        }
    }

    func block(_ otherID: String) async {
        let id = otherID.lowercased()
        guard id != userID else { return }
        do {
            try await parent.moderation.block(userID: userID, blockedID: id)
            blocked.insert(id)
            notice = "Usuário bloqueado. Você não verá mais as mensagens e fotos dele."
        } catch {
            notice = "Não foi possível bloquear agora."
        }
    }

    func isOwn(_ authorID: String) -> Bool { authorID.lowercased() == userID }
}
