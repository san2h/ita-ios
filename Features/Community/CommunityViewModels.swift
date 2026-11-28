import Foundation
import Observation

enum ListState: Equatable { case idle, loading, loaded, failed }

/// Denunciar e bloquear (Guideline 1.2), compartilhado por Serviços, Caronas, Mercado, BnB e Salve!.
@MainActor
@Observable
final class CommunityModeration {
    private(set) var blocked: Set<String> = []
    var notice: String?
    let repository: ModerationRepository

    init(repository: ModerationRepository) { self.repository = repository }

    func load(userID: String?) async {
        guard let userID else { return }
        if let ids = try? await repository.blockedUserIDs(userID: userID) { blocked = ids }
    }

    func isBlocked(_ id: String) -> Bool { blocked.contains(id.lowercased()) }

    func report(_ target: ReportTarget, reason: ReportReason, userID: String?) async {
        guard let userID else { return }
        do {
            try await repository.report(userID: userID, target: target, reason: reason)
            notice = "Denúncia enviada. Obrigado por ajudar a manter o +iTA seguro."
        } catch {
            notice = "Não foi possível enviar a denúncia agora."
        }
    }

    func unblock(_ otherID: String, userID: String?) async {
        let id = otherID.lowercased()
        guard let userID else { return }
        do {
            try await repository.unblock(userID: userID, blockedID: id)
            blocked.remove(id)
            notice = "Usuário desbloqueado."
        } catch {
            notice = "Não foi possível desbloquear agora."
        }
    }

    func block(_ otherID: String, userID: String?) async {
        let id = otherID.lowercased()
        guard let userID, id != userID.lowercased() else { return }
        do {
            try await repository.block(userID: userID, blockedID: id)
            blocked.insert(id)
            notice = "Usuário bloqueado. Você não verá mais o conteúdo dele."
        } catch {
            notice = "Não foi possível bloquear agora."
        }
    }
}

/// Destino de um chat de anúncio.
struct ChatRoute: Hashable {
    let kind: ListingKind
    let threadID: String
    /// Dono do anúncio (quem recebe a primeira mensagem de um interessado).
    let ownerID: String
    let title: String
    /// Quando a conversa é entre duas partes fixas (Delivery), quem recebe as mensagens.
    var counterpartID: String? = nil
}

@MainActor
@Observable
final class ThreadChatViewModel {
    let route: ChatRoute
    let userID: String
    var draft = ""
    var notice: String?
    private(set) var isSending = false
    private(set) var isUploading = false
    private(set) var allMessages: [ThreadMessage] = []

    static let maxLength = 1000

    private let repository: ThreadRepository
    private let uploader: MediaUploading?
    let moderation: CommunityModeration

    init(route: ChatRoute, userID: String, repository: ThreadRepository, uploader: MediaUploading?, moderation: CommunityModeration) {
        self.route = route
        self.userID = userID.lowercased()
        self.repository = repository
        self.uploader = uploader
        self.moderation = moderation
    }

    var isOwner: Bool { route.ownerID.lowercased() == userID }
    var supportsImages: Bool { route.kind.supportsImages && uploader != nil }
    var messages: [ThreadMessage] { allMessages.filter { !moderation.isBlocked($0.senderID) } }

    /// Para quem vai a próxima mensagem: o dono do anúncio, ou (se eu sou o dono) quem escreveu por último.
    var receiverID: String? {
        if let fixed = route.counterpartID { return fixed.lowercased() }
        if !isOwner { return route.ownerID.lowercased() }
        return allMessages.last { $0.senderID != userID }?.senderID
    }

    var canSend: Bool {
        let text = draft.trimmed
        return !text.isEmpty && text.count <= Self.maxLength && !isSending && receiverID != nil
    }

    func load() async {
        await moderation.load(userID: userID)
        await reload()
    }

    func reload() async {
        if let value = try? await repository.messages(kind: route.kind, threadID: route.threadID, userID: userID) { allMessages = value }
    }

    func send() async {
        let text = draft.trimmed
        guard canSend, let receiver = receiverID else { return }
        isSending = true
        defer { isSending = false }
        do {
            try await repository.send(kind: route.kind, threadID: route.threadID, senderID: userID, receiverID: receiver, content: text, imageURL: nil)
            draft = ""
            await reload()
        } catch {
            notice = "Não foi possível enviar a mensagem."
        }
    }

    func sendImage(jpeg: Data) async {
        guard supportsImages, let uploader, let receiver = receiverID else {
            notice = "Ainda não há quem receba esta foto. Espere a primeira mensagem."
            return
        }
        isUploading = true
        defer { isUploading = false }
        do {
            let url = try await uploader.upload(jpeg: jpeg, folder: "service_chat")
            try await repository.send(kind: route.kind, threadID: route.threadID, senderID: userID, receiverID: receiver,
                                      content: "📷 Imagem enviada", imageURL: url)
            await reload()
        } catch {
            notice = "Não foi possível enviar a imagem."
        }
    }

    func isOwn(_ senderID: String) -> Bool { senderID.lowercased() == userID }
}
