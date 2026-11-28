#if DEBUG
import Foundation

/// Dados fictícios para prints e testes (só DEBUG).
struct SampleDeliveryRepository: DeliveryRepository {
    var courier = CourierProfile(isCourier: true, vehicle: .moto)
    var current: Delivery?
    var open: [Delivery] = []

    static let me = SampleClubRepository.me

    func courierProfile(userID: String) async throws -> CourierProfile { courier }
    func registerCourier(userID: String, vehicle: CourierVehicle) async throws {}
    func activeDelivery(userID: String) async throws -> Delivery? { current }
    func delivery(id: String) async throws -> Delivery? { current }
    func pending(excluding userID: String) async throws -> [Delivery] { open }
    func create(_ draft: DeliveryDraft, clientID: String) async throws {}
    func accept(id: String, driverID: String) async throws -> Bool { true }
    func markArrived(id: String, driverID: String) async throws {}
    func confirmPickup(id: String, clientID: String) async throws {}
    func complete(id: String, driverID: String, distanceMeters: Int?) async throws {}
    func cancel(id: String) async throws {}
    func rate(id: String, clientID: String, stars: Int) async throws {}
}

extension DeliveryViewModel {
    /// Formulário preenchido (pedido ainda não enviado).
    static func formSample() -> DeliveryViewModel {
        let model = DeliveryViewModel(repository: SampleDeliveryRepository(), xp: SampleXPService())
        model.draft = DeliveryDraft(
            description: "Chave da pousada para o hóspede",
            origin: DeliveryPlace(address: "Rua Pedro Longo, Centro - Itacaré", latitude: -14.2788, longitude: -38.9961),
            destination: DeliveryPlace(address: "Praia da Concha - Itacaré", latitude: -14.2829, longitude: -38.9921))
        return model
    }

    /// Entrega com o entregador já na coleta, vista pelo cliente.
    static func activeSample() -> DeliveryViewModel {
        let delivery = Delivery(id: "d1", clientID: SampleDeliveryRepository.me, driverID: "driver-1",
                                description: "Chave da pousada para o hóspede",
                                originAddress: "Rua Pedro Longo, Centro - Itacaré", destAddress: "Praia da Concha - Itacaré",
                                originLat: -14.2788, originLng: -38.9961, destLat: -14.2829, destLng: -38.9921,
                                status: .arrived, clientName: "Você", driverName: "Beto Moto")
        return DeliveryViewModel(repository: SampleDeliveryRepository(current: delivery), xp: SampleXPService())
    }
}
#endif
