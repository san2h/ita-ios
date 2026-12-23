import Foundation
import Observation

@MainActor
@Observable
final class ServicesViewModel {
    enum Filter: String, CaseIterable, Identifiable {
        case all = "Todos", services = "Serviços", jobs = "Vagas"
        var id: String { rawValue }
    }

    private(set) var state: ListState = .idle
    private(set) var all: [ServiceProvider] = []
    private(set) var isSaving = false
    private(set) var myReviews: [String: ServiceReview] = [:]
    private(set) var completed: Set<String> = []
    var filter: Filter = .all
    var notice: String?

    let repository: ServicesRepository
    let threads: ThreadRepository
    let uploader: MediaUploading
    let xp: XPAwarding
    let moderation: CommunityModeration

    init(repository: ServicesRepository, threads: ThreadRepository, uploader: MediaUploading, xp: XPAwarding, moderation: CommunityModeration) {
        self.repository = repository; self.threads = threads; self.uploader = uploader; self.xp = xp; self.moderation = moderation
    }

    var providers: [ServiceProvider] {
        all.filter { !moderation.isBlocked($0.userID) && (filter == .all || (filter == .jobs) == $0.isJob) }
    }

    /// Pode avaliar quem já teve o serviço confirmado pelos dois lados, ou quer editar a própria avaliação.
    func canReview(_ provider: ServiceProvider) -> Bool {
        !provider.isJob && (completed.contains(provider.id) || myReviews[provider.id] != nil)
    }

    private func loadReviewState(userID: String?) async {
        guard let userID else { myReviews = [:]; completed = []; return }
        if let mine = try? await repository.myReviews(userID: userID) {
            myReviews = Dictionary(mine.map { ($0.providerID, $0) }, uniquingKeysWith: { first, _ in first })
        }
        if let ids = try? await repository.completedProviderIDs(userID: userID) { completed = ids }
    }

    func load(userID: String?) async {
        if all.isEmpty { state = .loading }
        await moderation.load(userID: userID)
        do {
            all = try await repository.providers()
            await loadReviewState(userID: userID)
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
            notice = ServerMessage.text(from: error) ?? (draft.isJob ? "Não foi possível salvar a vaga." : "Não foi possível salvar o serviço.")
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
        guard canReview(provider) else { notice = Self.reviewLockedText; return false }
        let existing = myReviews[provider.id]
        do {
            try await repository.review(providerID: provider.id, userID: userID, userName: userName, rating: rating, comment: comment.trimmed, editingID: existing?.id)
        } catch {
            notice = "Não foi possível salvar sua avaliação. Tente de novo."
            return false
        }
        if existing == nil { _ = await xp.award(action: "REVIEW_SERVICE", reference: "\(provider.id)_review_\(userID.lowercased())") }
        await load(userID: userID)
        return true
    }

    static let reviewLockedText = "Você pode avaliar depois que você e o prestador confirmarem o serviço no chat, no botão \"Serviço realizado\"."

    /// Pedido de orçamento (ou candidatura à vaga): manda a primeira mensagem e abre o chat. O dono do serviço só abre o chat.
    func startChat(with provider: ServiceProvider, userID: String) async -> ChatRoute? {
        let route = ChatRoute(kind: .service, threadID: provider.id, ownerID: provider.userID, title: provider.name, allowsCompletion: !provider.isJob)
        if provider.userID == userID.lowercased() { return route }
        do {
            try await threads.send(kind: .service, threadID: provider.id, senderID: userID, receiverID: provider.userID,
                                   content: provider.isJob ? "Olá! Tenho interesse na vaga \"\(provider.name)\" e gostaria de me candidatar."
                                       : "Olá! Tenho interesse nos seus serviços e gostaria de um orçamento.", imageURL: nil)
        } catch {
            notice = "Não foi possível iniciar o chat."
            return nil
        }
        if !provider.isJob { _ = await xp.award(action: "REQUEST_SERVICE", reference: provider.id) }
        return route
    }
}
