import Foundation
import Observation

@MainActor
@Observable
final class RentalsViewModel {
    private(set) var errorDetail: String?
    private(set) var state: ListState = .idle
    private(set) var all: [Rental] = []
    private(set) var isSaving = false
    private(set) var liked: Set<String> = []
    private(set) var following: Set<String> = []
    var notice: String?

    let repository: RentalsRepository
    let uploader: MediaUploading
    let xp: XPAwarding
    let moderation: CommunityModeration

    init(repository: RentalsRepository, uploader: MediaUploading, xp: XPAwarding, moderation: CommunityModeration) {
        self.repository = repository; self.uploader = uploader; self.xp = xp; self.moderation = moderation
    }

    var rentals: [Rental] { all.filter { !moderation.isBlocked($0.hostID) } }

    func load(userID: String?) async {
        if all.isEmpty { state = .loading }
        await moderation.load(userID: userID)
        do {
            all = try await repository.rentals()
            errorDetail = nil
            state = .loaded
        } catch {
            errorDetail = ErrorDetail.text(error)
            state = all.isEmpty ? .failed : .loaded
        }
    }

    func loadSocial(for rental: Rental, userID: String) async {
        let isLiked = (try? await repository.isLiked(rentalID: rental.id, userID: userID)) ?? false
        let isFollowing = (try? await repository.isFollowing(rentalID: rental.id, userID: userID)) ?? false
        if isLiked { liked.insert(rental.id) } else { liked.remove(rental.id) }
        if isFollowing { following.insert(rental.id) } else { following.remove(rental.id) }
    }

    func toggleLike(_ rental: Rental, userID: String) async {
        let next = !liked.contains(rental.id)
        do {
            try await repository.setLiked(next, rental: rental, userID: userID)
            if next { liked.insert(rental.id) } else { liked.remove(rental.id) }
            await load(userID: userID)
        } catch {
            notice = "Não foi possível curtir agora."
        }
    }

    func toggleFollow(_ rental: Rental, userID: String) async {
        let next = !following.contains(rental.id)
        do {
            try await repository.setFollowing(next, rental: rental, userID: userID)
            if next { following.insert(rental.id) } else { following.remove(rental.id) }
            await load(userID: userID)
        } catch {
            notice = "Não foi possível seguir agora."
        }
    }

    @discardableResult
    func save(_ draft: RentalDraft, newPhotos: [Data], keeping: [String], editing: Rental?, userID: String, userName: String) async -> Bool {
        guard draft.isValid, !isSaving else { return false }
        isSaving = true
        defer { isSaving = false }
        do {
            var urls = keeping
            for jpeg in newPhotos { urls.append(try await uploader.upload(jpeg: jpeg, folder: "rentals")) }
            let id = try await repository.save(draft, photoURLs: urls, hostID: userID, hostName: userName, editingID: editing?.id)
            await load(userID: userID)
            if editing == nil { _ = await xp.award(action: "CREATE_RENTAL", reference: id) }
            return true
        } catch {
            notice = "Não foi possível salvar a hospedagem."
            return false
        }
    }

    func delete(_ rental: Rental, userID: String) async {
        do {
            try await repository.delete(id: rental.id)
            await load(userID: userID)
        } catch {
            notice = "Não foi possível remover a hospedagem."
        }
    }

    func route(for rental: Rental) -> ChatRoute {
        ChatRoute(kind: .rental, threadID: rental.id, ownerID: rental.hostID, title: rental.title)
    }
}
