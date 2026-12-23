import CoreLocation
import Foundation
import Supabase

/// Regras do check-in. Quem decide é o banco (`registrar_checkin`): código secreto do QR, até 200 m do local
/// (mais a margem do GPS, até 100 m) e 1 por dia. A distância é conferida antes aqui só para responder na hora.
enum CheckInRules {
    static let maxDistanceMeters = 200.0
    static let maxMarginMeters = 100.0
    static let maxAccuracyMeters = 200.0

    enum Proximity: Equatable { case ok, tooFar(meters: Int), noLocation, weakSignal, noMerchantPoint }

    static func proximity(user: CLLocation?, merchant: CLLocationCoordinate2D?) -> Proximity {
        guard let merchant else { return .noMerchantPoint }
        guard let user else { return .noLocation }
        guard user.horizontalAccuracy >= 0, user.horizontalAccuracy <= maxAccuracyMeters else { return .weakSignal }
        let meters = GeoMath.meters(fromLat: user.coordinate.latitude, fromLng: user.coordinate.longitude,
                                    toLat: merchant.latitude, toLng: merchant.longitude)
        let limit = maxDistanceMeters + min(user.horizontalAccuracy, maxMarginMeters)
        return meters <= limit ? .ok : .tooFar(meters: Int(meters.rounded()))
    }
}

/// Resposta de `registrar_checkin`.
struct CheckInReceipt: Equatable, Decodable {
    /// Referência do XP.
    let id: String
    let alreadyToday: Bool

    enum CodingKeys: String, CodingKey { case status, id = "checkin_id" }

    init(id: String, alreadyToday: Bool = false) { self.id = id; self.alreadyToday = alreadyToday }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.id) else { throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "Check-in sem id") }
        self.id = id
        alreadyToday = c.lenientString(.status) == "ja_feito"
    }
}

protocol CheckInRepository: Sendable {
    func merchant(id: String) async throws -> Merchant?
    func register(merchantID: String, token: String, latitude: Double, longitude: Double, accuracy: Double) async throws -> CheckInReceipt
}

struct SupabaseCheckInRepository: CheckInRepository {
    let client: SupabaseClient

    private struct Params: Encodable {
        let p_merchant: String
        let p_token: String
        let p_lat: Double
        let p_lng: Double
        let p_precisao: Double
    }

    func merchant(id: String) async throws -> Merchant? {
        let rows: [Lossy<Merchant>] = try await client.from("merchants").select().eq("id", value: id).limit(1).execute().value
        return rows.compactMap(\.value).first
    }

    func register(merchantID: String, token: String, latitude: Double, longitude: Double, accuracy: Double) async throws -> CheckInReceipt {
        try await client.rpc("registrar_checkin", params: Params(p_merchant: merchantID, p_token: token, p_lat: latitude, p_lng: longitude,
                                                                 p_precisao: accuracy)).execute().value
    }
}
