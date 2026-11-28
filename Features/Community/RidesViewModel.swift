import Foundation
import Observation

@MainActor
@Observable
final class RidesViewModel {
    private(set) var state: ListState = .idle
    private(set) var all: [Ride] = []
    private(set) var isSaving = false
    var notice: String?

    let repository: RidesRepository
    let threads: ThreadRepository
    let xp: XPAwarding
    let moderation: CommunityModeration
    private let now: () -> Date

    init(repository: RidesRepository, threads: ThreadRepository, xp: XPAwarding, moderation: CommunityModeration,
         now: @escaping () -> Date = Date.init) {
        self.repository = repository; self.threads = threads; self.xp = xp; self.moderation = moderation; self.now = now
    }

    /// Só caronas de hoje em diante e de motoristas não bloqueados.
    var rides: [Ride] {
        let today = Ride.dayFormatter.string(from: now())
        return all.filter { !moderation.isBlocked($0.driverID) && ($0.date.isEmpty || $0.date >= today) }
    }

    var todayRides: [Ride] {
        let today = Ride.dayFormatter.string(from: now())
        return rides.filter { $0.date == today }
    }

    var scheduledRides: [Ride] {
        let today = Ride.dayFormatter.string(from: now())
        return rides.filter { $0.date != today }
    }

    func load(userID: String?) async {
        if all.isEmpty { state = .loading }
        await moderation.load(userID: userID)
        do {
            all = try await repository.openRides()
            state = .loaded
        } catch {
            state = all.isEmpty ? .failed : .loaded
        }
    }

    @discardableResult
    func create(_ draft: RideDraft, userID: String, userName: String) async -> Bool {
        guard draft.isValid, !isSaving else { return false }
        isSaving = true
        defer { isSaving = false }
        do {
            let id = try await repository.create(draft, driverID: userID, driverName: userName)
            await load(userID: userID)
            _ = await xp.award(action: "OFFER_RIDE", reference: id)
            return true
        } catch {
            notice = "Não foi possível publicar a carona."
            return false
        }
    }

    func close(_ ride: Ride, userID: String) async {
        do {
            try await repository.close(id: ride.id)
            await load(userID: userID)
        } catch {
            notice = "Não foi possível encerrar a carona."
        }
    }

    func startChat(for ride: Ride, userID: String) async -> ChatRoute? {
        let route = ChatRoute(kind: .ride, threadID: ride.id, ownerID: ride.driverID, title: "\(ride.origin) → \(ride.destination)")
        if ride.driverID == userID.lowercased() { return route }
        do {
            try await threads.send(kind: .ride, threadID: ride.id, senderID: userID, receiverID: ride.driverID,
                                   content: "Olá \(ride.driverName)! Tenho interesse na carona de \(ride.origin) para \(ride.destination).", imageURL: nil)
        } catch {
            notice = "Não foi possível pedir a carona."
            return nil
        }
        _ = await xp.award(action: "REQUEST_RIDE", reference: "\(ride.id)_\(userID.lowercased())")
        return route
    }
}
