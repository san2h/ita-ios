import Foundation
import Observation

@MainActor
@Observable
final class ServicesViewModel {
    private(set) var state: ListState = .idle
    private(set) var all: [ServiceProvider] = []
    private(set) var isSaving = false
    var notice: String?

    let repository: ServicesRepository
    let threads: ThreadRepository
    let uploader: MediaUploading
    let xp: XPAwarding
    let moderation: CommunityModeration

    init(repository: ServicesRepository, threads: ThreadRepository, uploader: MediaUploading, xp: XPAwarding, moderation: CommunityModeration) {
        self.repository = repository; self.threads = threads; self.uploader = uploader; self.xp = xp; self.moderation = moderation
    }

    var providers: [ServiceProvider] { all.filter { !moderation.isBlocked($0.userID) } }

    func load(userID: String?) async {
        if all.isEmpty { state = .loading }
        await moderation.load(userID: userID)
        do {
            all = try await repository.providers()
            state = .loaded
        } catch {
            state = all.isEmpty ? .failed : .loaded
        }
    }

    /// Cria ou edita. `photos` são JPEGs novos; `keeping` são as fotos que já estavam no anúncio.
    @discardableResult
    func save(_ draft: ServiceDraft, newPhotos: [Data], keeping: [String], editing: ServiceProvider?, userID: String) async -> Bool {
        guard draft.isValid, !isSaving else { return false }
        isSaving = true
        defer { isSaving = false }
        do {
            var urls = keeping
            for jpeg in newPhotos { urls.append(try await uploader.upload(jpeg: jpeg, folder: "services")) }
            try await repository.save(draft, photoURLs: urls, userID: userID, editingID: editing?.id)
            await load(userID: userID)
            return true
        } catch {
            notice = "Não foi possível salvar o serviço."
            return false
        }
    }

    func delete(_ provider: ServiceProvider, userID: String) async {
        do {
            try await repository.delete(id: provider.id)
            await load(userID: userID)
        } catch {
            notice = "Não foi possível remover o serviço."
        }
    }

    @discardableResult
    func review(_ provider: ServiceProvider, rating: Int, comment: String, userID: String, userName: String) async -> Bool {
        guard (1...5).contains(rating), provider.userID != userID.lowercased() else { return false }
        do {
            try await repository.review(providerID: provider.id, userID: userID, userName: userName, rating: rating, comment: comment.trimmed)
        } catch {
            notice = "Não foi possível enviar a avaliação. Talvez você já tenha avaliado este serviço."
            return false
        }
        _ = await xp.award(action: "REVIEW_SERVICE", reference: "\(provider.id)_review_\(userID.lowercased())")
        await load(userID: userID)
        return true
    }

    /// Pedido de orçamento: manda a primeira mensagem e abre o chat. O dono do serviço só abre o chat.
    func startChat(with provider: ServiceProvider, userID: String) async -> ChatRoute? {
        let route = ChatRoute(kind: .service, threadID: provider.id, ownerID: provider.userID, title: provider.name)
        if provider.userID == userID.lowercased() { return route }
        do {
            try await threads.send(kind: .service, threadID: provider.id, senderID: userID, receiverID: provider.userID,
                                   content: "Olá! Tenho interesse nos seus serviços e gostaria de um orçamento.", imageURL: nil)
        } catch {
            notice = "Não foi possível iniciar o chat."
            return nil
        }
        _ = await xp.award(action: "REQUEST_SERVICE", reference: provider.id)
        return route
    }
}
