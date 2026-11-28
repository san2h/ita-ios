import CoreLocation
import Foundation
import Observation

/// +iTA Entregas: pedido entre moradores (sem pagamento no app; o combinado é feito no chat).
@MainActor
@Observable
final class DeliveryViewModel {
    enum Role { case client, courier }

    var role: Role = .client
    var draft = DeliveryDraft()
    var vehicleChoice: CourierVehicle = .moto
    var acceptedTerms = false
    var notice: String?
    var ratingTarget: Delivery?

    private(set) var active: Delivery?
    private(set) var pending: [Delivery] = []
    private(set) var courier: CourierProfile = .notRegistered
    private(set) var state: ListState = .idle
    private(set) var isBusy = false

    let repository: DeliveryRepository
    let xp: XPAwarding
    private var lastActive: Delivery?

    init(repository: DeliveryRepository, xp: XPAwarding) {
        self.repository = repository; self.xp = xp
    }

    /// Uma rodada de atualização (a tela chama a cada 5 s com ela aberta).
    func load(userID: String) async {
        if state == .idle { state = .loading }
        do {
            let current = try await repository.activeDelivery(userID: userID)
            if let previous = lastActive, current == nil || current?.id != previous.id {
                await resolveEnd(of: previous, userID: userID)
            }
            active = current
            lastActive = current
            if courier == .notRegistered, let profile = try? await repository.courierProfile(userID: userID) { courier = profile }
            if courier.isCourier && current == nil {
                pending = try await repository.pending(excluding: userID)
            } else {
                pending = []
            }
            state = .loaded
        } catch {
            state = active == nil && pending.isEmpty && state != .loaded ? .failed : .loaded
        }
    }

    /// Quando a entrega some da lista de ativas: descobre se foi concluída ou cancelada.
    private func resolveEnd(of previous: Delivery, userID: String) async {
        guard let final = try? await repository.delivery(id: previous.id) else { return }
        switch final.status {
        case .completed where final.isClient(userID) && final.rating == nil:
            ratingTarget = final
        case .canceled:
            notice = "A entrega \"\(final.description)\" foi cancelada."
        default:
            break
        }
    }

    // MARK: Cliente

    func requestDelivery(userID: String) async {
        guard draft.isValid, !isBusy else { return }
        guard draft.origin != nil, draft.destination != nil else { notice = "Escolha a coleta e a entrega no mapa."; return }
        isBusy = true
        defer { isBusy = false }
        do {
            try await repository.create(draft, clientID: userID)
            draft = DeliveryDraft()
            await load(userID: userID)
        } catch {
            notice = "Não foi possível pedir a entrega. Tente de novo."
        }
    }

    func confirmPickup(userID: String) async {
        guard let delivery = active, delivery.isClient(userID), delivery.status == .arrived else { return }
        await run("Não foi possível confirmar a retirada.", userID: userID) {
            try await self.repository.confirmPickup(id: delivery.id, clientID: userID)
        }
    }

    func rate(stars: Int, userID: String) async {
        guard let target = ratingTarget else { return }
        do {
            try await repository.rate(id: target.id, clientID: userID, stars: stars)
            ratingTarget = nil
            notice = "Obrigado por avaliar!"
        } catch {
            notice = "Não foi possível enviar a avaliação."
        }
    }

    func skipRating() { ratingTarget = nil }

    // MARK: Entregador

    func registerCourier(userID: String) async {
        guard acceptedTerms, !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            try await repository.registerCourier(userID: userID, vehicle: vehicleChoice)
            courier = CourierProfile(isCourier: true, vehicle: vehicleChoice)
            await load(userID: userID)
        } catch {
            notice = "Não foi possível concluir o cadastro."
        }
    }

    func accept(_ delivery: Delivery, userID: String) async {
        guard courier.isCourier, !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            if try await repository.accept(id: delivery.id, driverID: userID) == false {
                notice = "Outro entregador já pegou este pedido."
            }
        } catch {
            notice = "Não foi possível aceitar o pedido."
        }
        await load(userID: userID)
    }

    /// Só vale com GPS real e a até 250 m da coleta (nunca usa o centro da cidade como substituto).
    func arrived(at location: CLLocationCoordinate2D?, userID: String) async {
        guard let delivery = active, delivery.isDriver(userID), delivery.status == .accepted else { return }
        switch DeliveryRules.checkArrival(driver: location, pickup: delivery.origin) {
        case .noLocation: notice = "Ative a localização para confirmar a chegada."
        case .noPickupPoint: notice = "Este pedido não tem o ponto de coleta no mapa."
        case .tooFar(let meters): notice = "Você ainda está a \(meters) m da coleta. Chegue a até 250 m para confirmar."
        case .ok:
            await run("Não foi possível confirmar a chegada.", userID: userID) {
                try await self.repository.markArrived(id: delivery.id, driverID: userID)
            }
        }
    }

    func complete(userID: String) async {
        guard let delivery = active, delivery.isDriver(userID), delivery.status == .inTransit, !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            try await repository.complete(id: delivery.id, driverID: userID, distanceMeters: delivery.routeMeters)
            lastActive = nil
            // O servidor confere (entrega concluída por você; bike paga mais) e limita por dia.
            let award = await xp.award(action: "DELIVERY_COMPLETE", reference: delivery.id)
            notice = award.awarded ? "Entrega concluída! +\(award.amount) XP." : "Entrega concluída!"
            active = nil
            await load(userID: userID)
        } catch {
            notice = "Não foi possível concluir a entrega."
        }
    }

    // MARK: Ambos

    func cancel(userID: String) async {
        guard let delivery = active, delivery.status.isCancelable else { return }
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            try await repository.cancel(id: delivery.id)
            lastActive = nil
            notice = "Entrega cancelada."
        } catch {
            notice = "Não foi possível cancelar."
        }
        await load(userID: userID)
    }

    func chatRoute(userID: String) -> ChatRoute? {
        guard let delivery = active, delivery.status != .pending, let driver = delivery.driverID else { return nil }
        let other = delivery.isClient(userID) ? driver : delivery.clientID
        return ChatRoute(kind: .delivery, threadID: delivery.id, ownerID: delivery.clientID, title: delivery.description, counterpartID: other)
    }

    /// Distância (m) do entregador até a coleta, se houver GPS e ponto.
    static func pickupDistance(of delivery: Delivery, from location: CLLocationCoordinate2D?) -> Int? {
        guard let location, let origin = delivery.origin else { return nil }
        return Int(GeoMath.meters(fromLat: location.latitude, fromLng: location.longitude,
                                  toLat: origin.latitude, toLng: origin.longitude).rounded())
    }

    private func run(_ failure: String, userID: String, _ action: @escaping () async throws -> Void) async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        do { try await action() } catch { notice = failure }
        await load(userID: userID)
    }
}
