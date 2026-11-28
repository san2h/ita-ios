import CoreLocation
import Foundation
import Observation

/// Mapa ao vivo das caronas: opt-in, localização só enquanto a tela está aberta.
/// Mostra apenas o papel oposto ao meu (motorista vê passageiros e vice-versa) e ignora bloqueados.
@MainActor
@Observable
final class LiveRidesViewModel {
    struct Banner: Equatable { let message: String; let isArrival: Bool }

    private(set) var mode: LiveMode?
    private(set) var others: [LiveParticipant] = []
    private(set) var myCoordinate: CLLocationCoordinate2D?
    private(set) var banner: Banner?
    private(set) var xpEarned: Int?
    private(set) var hasConsented: Bool

    private let channel: LiveRidesChannel
    private let xp: XPAwarding
    private let moderation: CommunityModeration
    private let defaults: UserDefaults
    private let now: () -> Date
    private let minPublishInterval: TimeInterval

    private var tracker = ProximityTracker()
    private var raw: [LiveParticipant] = []
    private var userID: String?
    private var userName = "Caroneiro"
    private var listener: Task<Void, Never>?
    private var bannerTask: Task<Void, Never>?
    private var lastPublish: Date?

    static let consentKey = "liveRides.consent.v1"

    init(channel: LiveRidesChannel, xp: XPAwarding, moderation: CommunityModeration,
         defaults: UserDefaults = .standard, minPublishInterval: TimeInterval = 3, now: @escaping () -> Date = Date.init) {
        self.channel = channel; self.xp = xp; self.moderation = moderation
        self.defaults = defaults; self.minPublishInterval = minPublishInterval; self.now = now
        hasConsented = defaults.bool(forKey: Self.consentKey)
    }

    var isActive: Bool { mode != nil }

    func acceptConsent() {
        defaults.set(true, forKey: Self.consentKey)
        hasConsented = true
    }

    /// Começa a compartilhar. Só depois do aceite; a posição só é enviada com um GPS real.
    func start(mode newMode: LiveMode, userID: String, name: String) async {
        guard hasConsented else { return }
        let id = userID.lowercased()
        if listener == nil { await join(userID: id) }
        self.userID = id
        userName = name
        mode = newMode
        tracker.reset()
        lastPublish = nil
        recompute()
        if let myCoordinate { await publishIfDue(myCoordinate, force: true) }
    }

    /// Para de compartilhar, mas continua vendo o mapa (se a tela estiver aberta).
    func stopSharing() async {
        mode = nil
        lastPublish = nil
        tracker.reset()
        await channel.stopPublishing()
        recompute()
    }

    /// Chamado ao sair da tela: some do mapa dos outros e fecha a conexão.
    func close() async {
        mode = nil
        lastPublish = nil
        listener?.cancel(); listener = nil
        bannerTask?.cancel()
        await channel.leave()
        raw = []; others = []; banner = nil
        tracker.reset()
    }

    /// Observa o canal sem compartilhar (para ver quem está por perto antes de iniciar).
    func watch(userID: String) async {
        guard hasConsented, listener == nil else { return }
        self.userID = userID.lowercased()
        await join(userID: userID.lowercased())
    }

    func locationUpdated(_ coordinate: CLLocationCoordinate2D) async {
        myCoordinate = coordinate
        recompute()
        await publishIfDue(coordinate, force: false)
    }

    // MARK: Interno

    private func join(userID: String) async {
        let stream = await channel.join(userID: userID)
        listener = Task { [weak self] in
            for await people in stream {
                guard let self else { return }
                self.raw = people
                self.recompute()
            }
        }
    }

    private func publishIfDue(_ coordinate: CLLocationCoordinate2D, force: Bool) async {
        guard let mode, let userID else { return }
        let current = now()
        if !force, let lastPublish, current.timeIntervalSince(lastPublish) < minPublishInterval { return }
        lastPublish = current
        await channel.publish(LiveParticipant(userId: userID, name: userName, type: mode,
                                              lat: coordinate.latitude, lng: coordinate.longitude))
    }

    private func recompute() {
        guard let userID else { others = []; return }
        let visible = raw
            .filter(\.isValid)
            .map(\.sanitized)
            .filter { $0.userId != userID && !moderation.isBlocked($0.userId) }
            .filter { mode == nil || $0.type == mode?.opposite }
        others = visible.sorted { $0.userId < $1.userId }
        guard let mode, let myCoordinate else { return }
        for person in others where person.type == mode.opposite {
            let meters = GeoMath.meters(fromLat: myCoordinate.latitude, fromLng: myCoordinate.longitude,
                                        toLat: person.lat, toLng: person.lng)
            if let level = tracker.update(id: person.userId, meters: meters) { announce(level, person: person) }
        }
    }

    private func announce(_ level: ProximityLevel, person: LiveParticipant) {
        banner = Banner(message: level.message(name: person.name), isArrival: level == .arrived)
        bannerTask?.cancel()
        bannerTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { self?.banner = nil }
        }
        guard level == .arrived else { return }
        Task { [weak self] in
            guard let self else { return }
            // O servidor valida a referência e o limite diário.
            let award = await self.xp.award(action: "MEET_RIDE", reference: person.userId)
            if award.awarded { self.xpEarned = award.amount }
        }
    }

    func dismissXP() { xpEarned = nil }
}
