import Foundation
import Observation

@MainActor
@Observable
final class AdminViewModel {
    private(set) var reports: [AdminReport] = []
    private(set) var metrics: AdminMetrics?
    private(set) var isLoading = false
    private(set) var isWorking = false
    private(set) var loadFailed = false
    private(set) var notice: String?

    let repository: AdminRepository

    init(repository: AdminRepository) { self.repository = repository }

    var openReports: [AdminReport] { reports.filter(\.isOpen) }
    var closedReports: [AdminReport] { reports.filter { !$0.isOpen } }

    func load() async {
        isLoading = true; loadFailed = false
        defer { isLoading = false }
        do {
            async let r = repository.reports()
            async let m = repository.metrics()
            reports = try await r
            metrics = try? await m
        } catch { loadFailed = true }
    }

    func review(_ report: AdminReport, status: String) async {
        guard !isWorking else { return }
        isWorking = true; defer { isWorking = false }
        do {
            try await repository.review(reportID: report.id, status: status)
            await refreshReports()
        } catch { notice = "Não foi possível atualizar a denúncia." }
    }

    func removeContent(of report: AdminReport) async {
        guard !isWorking, report.canRemoveContent else { return }
        isWorking = true; defer { isWorking = false }
        do {
            notice = try await repository.removeContent(reportID: report.id).capitalizedFirst
            await refreshReports()
        } catch { notice = "Não foi possível remover o conteúdo." }
    }

    private func refreshReports() async {
        if let fresh = try? await repository.reports() { reports = fresh }
        if let m = try? await repository.metrics() { metrics = m }
    }

    // MARK: Eventos

    /// Devolve `true` se salvou.
    func saveEvent(_ draft: EventDraft, editingID: String?) async -> Bool {
        if let error = draft.validationError { notice = error; return false }
        guard !isWorking else { return false }
        isWorking = true; defer { isWorking = false }
        do { try await repository.saveEvent(draft, editingID: editingID); return true }
        catch { notice = "Não foi possível salvar o evento. Confira as permissões de admin."; return false }
    }

    func deleteEvent(id: String) async -> Bool {
        guard !isWorking else { return false }
        isWorking = true; defer { isWorking = false }
        do { try await repository.deleteEvent(id: id); return true }
        catch { notice = "Não foi possível excluir o evento."; return false }
    }

    // MARK: Atitude Positiva

    func saveAtitude(kind: AtitudeKind, draft: AtitudeDraft, editingID: String?) async -> Bool {
        if let error = draft.validationError(kind: kind) { notice = error; return false }
        guard !isWorking else { return false }
        isWorking = true; defer { isWorking = false }
        do { try await repository.saveAtitude(kind: kind, draft: draft, editingID: editingID); return true }
        catch { notice = "Não foi possível salvar. Confira as permissões de admin."; return false }
    }

    func leagueRequests(_ leagueID: String) async -> [LeagueRequest] {
        (try? await repository.pendingLeagueRequests(leagueID: leagueID)) ?? []
    }

    func decide(_ request: LeagueRequest, approve: Bool) async -> Bool {
        do { try await repository.decideLeagueRequest(id: request.id, approve: approve); return true }
        catch { notice = "Não foi possível atualizar a solicitação."; return false }
    }

    func startLeague(_ id: String) async -> Bool {
        do { try await repository.startLeague(id: id); return true } catch { notice = "Não foi possível iniciar a liga."; return false }
    }

    func addOption(pollID: String, text: String) async -> Bool {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.count >= 1, clean.count <= 120 else { notice = "Digite a opção (até 120 letras)."; return false }
        do { try await repository.addPollOption(pollID: pollID, text: clean); return true } catch { notice = "Não foi possível adicionar a opção."; return false }
    }

    func clearNotice() { notice = nil }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
