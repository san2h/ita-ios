import Foundation
import Observation

@MainActor
@Observable
final class MarketViewModel {
    private(set) var state: ListState = .idle
    private(set) var all: [MarketProduct] = []
    private(set) var isSaving = false
    var query = ""
    var category: String?
    var notice: String?

    let repository: MarketRepository
    let uploader: MediaUploading
    let moderation: CommunityModeration

    init(repository: MarketRepository, uploader: MediaUploading, moderation: CommunityModeration) {
        self.repository = repository; self.uploader = uploader; self.moderation = moderation
    }

    /// Sem acento e sem diferença de maiúsculas, como a busca do Mapa.
    var products: [MarketProduct] {
        let needle = query.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).trimmed
        return all.filter { product in
            guard !moderation.isBlocked(product.sellerID) else { return false }
            if let category, product.category != category { return false }
            guard !needle.isEmpty else { return true }
            let haystack = (product.title + " " + product.description).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            return haystack.contains(needle)
        }
    }

    func load(userID: String?) async {
        if all.isEmpty { state = .loading }
        await moderation.load(userID: userID)
        do {
            all = try await repository.products()
            state = .loaded
        } catch {
            state = all.isEmpty ? .failed : .loaded
        }
    }

    @discardableResult
    func create(_ draft: MarketProductDraft, photo: Data?, userID: String, userName: String) async -> Bool {
        guard draft.isValid, !isSaving else { return false }
        isSaving = true
        defer { isSaving = false }
        do {
            var url: String?
            if let photo { url = try await uploader.upload(jpeg: photo, folder: "products") }
            try await repository.create(draft, imageURL: url, sellerID: userID, sellerName: userName)
            await load(userID: userID)
            return true
        } catch {
            notice = "Não foi possível publicar o anúncio."
            return false
        }
    }

    func delete(_ product: MarketProduct, userID: String) async {
        do {
            try await repository.delete(id: product.id)
            await load(userID: userID)
        } catch {
            notice = "Não foi possível encerrar o anúncio."
        }
    }

    func route(for product: MarketProduct) -> ChatRoute {
        ChatRoute(kind: .product, threadID: product.id, ownerID: product.sellerID, title: product.title)
    }
}
