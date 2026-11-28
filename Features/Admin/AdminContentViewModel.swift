import Foundation
import Observation

@MainActor
@Observable
final class AdminContentViewModel {
    private(set) var places: [AdminPlace] = []
    private(set) var claims: [AdminClaim] = []
    private(set) var promotions: [AdminPromotion] = []
    private(set) var clubs: [Club] = []
    private(set) var isLoading = false
    private(set) var isWorking = false
    private(set) var notice: String?

    let repository: AdminContentRepository

    init(repository: AdminContentRepository) { self.repository = repository }

    func clearNotice() { notice = nil }

    func loadPlaces() async {
        isLoading = true; defer { isLoading = false }
        do { places = try await repository.places() } catch { notice = "Não foi possível carregar os locais." }
    }

    func loadClaims() async {
        isLoading = true; defer { isLoading = false }
        do { claims = try await repository.claims() } catch { notice = "Não foi possível carregar as reivindicações." }
    }

    func loadPromotions() async {
        isLoading = true; defer { isLoading = false }
        do { promotions = try await repository.promotions() } catch { notice = "Não foi possível carregar as promoções." }
    }

    func loadClubs() async {
        isLoading = true; defer { isLoading = false }
        do { clubs = try await repository.clubs() } catch { notice = "Não foi possível carregar os clubes." }
    }

    /// Devolve `true` se salvou.
    func savePlace(_ draft: PlaceDraft, editingID: String?) async -> Bool {
        if let error = draft.validationError { notice = error; return false }
        guard !isWorking else { return false }
        isWorking = true; defer { isWorking = false }
        do { try await repository.savePlace(draft, editingID: editingID) }
        catch { notice = "Não foi possível salvar o local. Confira as permissões de admin."; return false }
        await loadPlaces()
        return true
    }

    func decideClaim(_ claim: AdminClaim, approve: Bool) async {
        guard !isWorking else { return }
        isWorking = true; defer { isWorking = false }
        do {
            try await repository.decideClaim(id: claim.id, approve: approve)
            claims.removeAll { $0.id == claim.id }
            notice = approve ? "Reivindicação aprovada." : "Reivindicação recusada."
        } catch { notice = "Não foi possível concluir. Confira se você é admin e se o SQL do servidor foi aplicado." }
    }

    /// Devolve `true` se publicou o aviso.
    func createPromotion(_ draft: PromotionNoticeDraft) async -> Bool {
        if let error = draft.validationError { notice = error; return false }
        guard !isWorking else { return false }
        isWorking = true; defer { isWorking = false }
        do { try await repository.createPromotion(draft) }
        catch { notice = "Não foi possível publicar o aviso. Confira as permissões de admin."; return false }
        await loadPromotions()
        return true
    }

    func updatePromotion(_ promotion: AdminPromotion) async -> Bool {
        if let error = promotion.validationError { notice = error; return false }
        guard !isWorking else { return false }
        isWorking = true; defer { isWorking = false }
        do { try await repository.updatePromotion(promotion) }
        catch { notice = "Não foi possível salvar a promoção."; return false }
        await loadPromotions()
        return true
    }

    func deletePromotion(_ promotion: AdminPromotion) async {
        guard !isWorking else { return }
        isWorking = true; defer { isWorking = false }
        do { try await repository.deletePromotion(id: promotion.id); promotions.removeAll { $0.id == promotion.id } }
        catch { notice = "Não foi possível excluir a promoção." }
    }

    func saveClub(_ draft: ClubDraft, editingID: String?) async -> Bool {
        if let error = draft.validationError { notice = error; return false }
        guard !isWorking else { return false }
        isWorking = true; defer { isWorking = false }
        do { try await repository.saveClub(draft, editingID: editingID) }
        catch { notice = "Não foi possível salvar o clube."; return false }
        await loadClubs()
        return true
    }

    func deleteClub(_ club: Club) async {
        guard !isWorking else { return }
        isWorking = true; defer { isWorking = false }
        do { try await repository.deleteClub(id: club.id); clubs.removeAll { $0.id == club.id } }
        catch { notice = "Não foi possível excluir o clube." }
    }
}
