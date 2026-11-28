import CoreLocation
import Foundation

enum DeliveryStatus: String, Equatable, Sendable {
    case pending, accepted, arrived, inTransit = "in_transit", completed, canceled, unknown

    /// O web grava `canceled`; aceita também `cancelled`.
    static func parse(_ raw: String?) -> DeliveryStatus {
        let text = raw?.lowercased() ?? ""
        if text == "cancelled" { return .canceled }
        return DeliveryStatus(rawValue: text) ?? .unknown
    }

    var isActive: Bool { self == .pending || self == .accepted || self == .arrived || self == .inTransit }
    /// Cancelável enquanto o pacote não saiu.
    var isCancelable: Bool { self == .pending || self == .accepted || self == .arrived }

    var text: String {
        switch self {
        case .pending: "Buscando entregador…"
        case .accepted: "Entregador a caminho da coleta"
        case .arrived: "Entregador no local de coleta"
        case .inTransit: "Pacote a caminho do destino"
        case .completed: "Entrega concluída"
        case .canceled: "Entrega cancelada"
        case .unknown: "—"
        }
    }
}

enum CourierVehicle: String, CaseIterable, Identifiable, Sendable {
    case moto, bike
    var id: String { rawValue }
    var title: String { self == .moto ? "Moto" : "Bike" }
    var symbol: String { self == .moto ? "motorcycle.fill" : "bicycle" }
}

struct CourierProfile: Equatable, Sendable {
    var isCourier: Bool
    var vehicle: CourierVehicle
    static let notRegistered = CourierProfile(isCourier: false, vehicle: .moto)
}

/// Linha de `deliveries` (+ nomes vindos de `profiles`).
struct Delivery: Identifiable, Equatable, Decodable, Sendable {
    let id: String
    let clientID: String
    var driverID: String?
    var description: String
    var originAddress: String
    var destAddress: String
    var originLat: Double?
    var originLng: Double?
    var destLat: Double?
    var destLng: Double?
    var status: DeliveryStatus
    var rating: Int?
    var distanceMeters: Int?
    var clientName: String = "Cliente"
    var driverName: String?

    init(id: String, clientID: String, driverID: String? = nil, description: String, originAddress: String, destAddress: String,
         originLat: Double? = nil, originLng: Double? = nil, destLat: Double? = nil, destLng: Double? = nil,
         status: DeliveryStatus = .pending, rating: Int? = nil, distanceMeters: Int? = nil,
         clientName: String = "Cliente", driverName: String? = nil) {
        self.id = id; self.clientID = clientID.lowercased(); self.driverID = driverID?.lowercased(); self.description = description
        self.originAddress = originAddress; self.destAddress = destAddress
        self.originLat = originLat; self.originLng = originLng; self.destLat = destLat; self.destLng = destLng
        self.status = status; self.rating = rating; self.distanceMeters = distanceMeters
        self.clientName = clientName; self.driverName = driverName
    }

    enum CodingKeys: String, CodingKey {
        case id, description, status, rating
        case clientID = "client_id", driverID = "driver_id", originAddress = "origin_address", destAddress = "dest_address"
        case originLat = "origin_lat", originLng = "origin_lng", destLat = "dest_lat", destLng = "dest_lng"
        case distanceMeters = "distance_meters"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.id), let client = c.lenientString(.clientID) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "Entrega inválida")
        }
        self.id = id
        clientID = client.lowercased()
        driverID = c.lenientString(.driverID)?.lowercased()
        description = c.lenientString(.description) ?? "Pacote"
        originAddress = c.lenientString(.originAddress) ?? "—"
        destAddress = c.lenientString(.destAddress) ?? "—"
        originLat = c.lenientDouble(.originLat); originLng = c.lenientDouble(.originLng)
        destLat = c.lenientDouble(.destLat); destLng = c.lenientDouble(.destLng)
        status = DeliveryStatus.parse(c.lenientString(.status))
        rating = c.lenientInt(.rating)
        distanceMeters = c.lenientInt(.distanceMeters)
    }

    var origin: CLLocationCoordinate2D? { Self.coordinate(originLat, originLng) }
    var destination: CLLocationCoordinate2D? { Self.coordinate(destLat, destLng) }

    private static func coordinate(_ lat: Double?, _ lng: Double?) -> CLLocationCoordinate2D? {
        guard let lat, let lng, lat.isFinite, lng.isFinite, (-90.0...90.0).contains(lat), (-180.0...180.0).contains(lng) else { return nil }
        return CLLocationCoordinate2D(latitude: lat, longitude: lng)
    }

    /// Distância em linha reta coleta → entrega (m), como o web calcula ao concluir.
    var routeMeters: Int? {
        guard let a = origin, let b = destination else { return nil }
        return Int(GeoMath.meters(fromLat: a.latitude, fromLng: a.longitude, toLat: b.latitude, toLng: b.longitude).rounded())
    }

    func isClient(_ userID: String) -> Bool { clientID == userID.lowercased() }
    func isDriver(_ userID: String) -> Bool { driverID == userID.lowercased() }
}

/// Um ponto escolhido no mapa.
struct DeliveryPlace: Equatable, Sendable {
    var address: String
    var latitude: Double
    var longitude: Double
}

struct DeliveryDraft: Equatable, Sendable {
    var description = ""
    var origin: DeliveryPlace?
    var destination: DeliveryPlace?

    /// Coordenadas dos dois pontos são obrigatórias: a conferência de chegada e a distância dependem delas.
    var isValid: Bool {
        !description.trimmed.isEmpty
            && !(origin?.address.trimmed.isEmpty ?? true)
            && !(destination?.address.trimmed.isEmpty ?? true)
    }
}

/// Regras de chegada do entregador (250 m, como o web).
enum DeliveryRules {
    static let arrivalRadiusMeters = 250.0

    enum ArrivalCheck: Equatable {
        case ok
        case tooFar(meters: Int)
        case noLocation
        case noPickupPoint
    }

    static func checkArrival(driver: CLLocationCoordinate2D?, pickup: CLLocationCoordinate2D?) -> ArrivalCheck {
        guard let pickup else { return .noPickupPoint }
        guard let driver else { return .noLocation }
        let meters = GeoMath.meters(fromLat: driver.latitude, fromLng: driver.longitude, toLat: pickup.latitude, toLng: pickup.longitude)
        return meters <= arrivalRadiusMeters ? .ok : .tooFar(meters: Int(meters.rounded()))
    }
}
