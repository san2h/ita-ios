import Foundation
import Observation

@MainActor
@Observable
final class AtitudeViewModel {
    var kind: AtitudeKind = .ligas
    private(set) var itemsByKind: [AtitudeKind: [AtitudeItem]] = [:]
    private(set) var loading: Set<AtitudeKind> = []
    private(set) var failed: Set<AtitudeKind> = []

    let repository: AtitudeRepository

    init(repository: AtitudeRepository) { self.repository = repository }

    var items: [AtitudeItem] { itemsByKind[kind] ?? [] }
    var isLoading: Bool { loading.contains(kind) && itemsByKind[kind] == nil }
    var hasFailed: Bool { failed.contains(kind) && itemsByKind[kind] == nil }

    func load(_ kind: AtitudeKind, force: Bool = false) async {
        if !force, itemsByKind[kind] != nil { return }
        loading.insert(kind); failed.remove(kind)
        defer { loading.remove(kind) }
        do { itemsByKind[kind] = try await repository.items(kind) } catch { failed.insert(kind) }
    }

    func detail(kind: AtitudeKind, item: AtitudeItem, userID: String?) -> AtitudeDetailViewModel {
        AtitudeDetailViewModel(kind: kind, item: item, userID: userID, repository: repository)
    }
}

@MainActor
@Observable
final class AtitudeDetailViewModel {
    let kind: AtitudeKind
    let item: AtitudeItem
    private let userID: String?
    private let repository: AtitudeRepository
    private let now: () -> Date

    private(set) var photos: [URL] = []
    private(set) var tally: PollTally?
    private(set) var ranking: [LeagueAthlete] = []
    private(set) var membership: LeagueMembership = .none
    private(set) var isLoading = false
    private(set) var isWorking = false
    private(set) var message: String?

    init(kind: AtitudeKind, item: AtitudeItem, userID: String?, repository: AtitudeRepository, now: @escaping () -> Date = Date.init) {
        self.kind = kind; self.item = item; self.userID = userID; self.repository = repository; self.now = now
    }

    var isSignedIn: Bool { userID != nil }
    var isPollOpen: Bool { kind == .votacoes && PollRules.isOpen(item, now: now()) }
    var myVote: String? { tally?.myVote(userID) }
    var canVote: Bool { isPollOpen && isSignedIn && myVote == nil && !isWorking }
    var canRequestToJoin: Bool { kind == .ligas && isSignedIn && membership == .none && !isWorking }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        photos = (try? await repository.photos(kind: kind, itemID: item.id)) ?? []
        switch kind {
        case .votacoes:
            tally = try? await repository.pollTally(pollID: item.id)
        case .ligas:
            ranking = (try? await repository.leagueRanking(leagueID: item.id)) ?? []
            if let userID { membership = (try? await repository.leagueMembership(leagueID: item.id, userID: userID)) ?? .none }
        default: break
        }
    }

    func vote(_ option: PollOption) async {
        guard let userID, canVote else { return }
        isWorking = true; defer { isWorking = false }
        do {
            try await repository.vote(pollID: item.id, optionID: option.id, userID: userID)
            message = "Seu voto foi registrado."
        } catch {
            // Se já havia voto (corrida ou outro aparelho), o recarregamento mostra o voto existente.
            message = "Não foi possível registrar o voto. Se você já votou, ele aparece marcado."
        }
        tally = try? await repository.pollTally(pollID: item.id)
    }

    func requestToJoin(chessUsername raw: String) async {
        guard let userID, canRequestToJoin else { return }
        guard let name = LeagueJoinRules.cleanUsername(raw) else {
            message = "Digite seu nick do Chess.com (3 a 25 letras, números, _ ou -)."
            return
        }
        isWorking = true; defer { isWorking = false }
        do {
            try await repository.requestToJoin(leagueID: item.id, userID: userID, chessUsername: name)
            membership = .pending
            message = "Solicitação enviada! Aguarde a aprovação da organização."
        } catch { message = "Não foi possível enviar a solicitação agora." }
    }

    func clearMessage() { message = nil }
}
