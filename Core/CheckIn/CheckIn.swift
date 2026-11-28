import CoreLocation
import Foundation
import Supabase

/// Regras do check-in (mais estritas que o web: além do QR, exige estar perto do comércio).
enum CheckInRules {
    static let maxDistanceMeters = 300.0
    static let maxAccuracyMeters = 200.0

    /// Aceita `https://itacare.app/checkin/<id>`, `itacare.app/checkin/<id>` ou só o id. Qualquer outro endereço é recusado.
    static func merchantID(fromQR raw: String) -> String? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= 200 else { return nil }
        if text.contains("/") || text.contains(".") {
            let withScheme = text.contains("://") ? text : "https://\(text)"
            guard let url = URL(string: withScheme), let host = url.host?.lowercased(),
                  host == "itacare.app" || host == "www.itacare.app" else { return nil }
            let parts = url.pathComponents.filter { $0 != "/" }
            guard parts.count == 2, parts[0].lowercased() == "checkin" else { return nil }
            return validID(parts[1])
        }
        return validID(text)
    }

    private static func validID(_ id: String) -> String? {
        guard !id.isEmpty, id.count <= 64, id.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" }) else { return nil }
        return id.lowercased()
    }

    enum Proximity: Equatable { case ok, tooFar(meters: Int), noLocation, weakSignal, noMerchantPoint }

    static func proximity(user: CLLocation?, merchant: CLLocationCoordinate2D?) -> Proximity {
        guard let merchant else { return .noMerchantPoint }
        guard let user else { return .noLocation }
        guard user.horizontalAccuracy >= 0, user.horizontalAccuracy <= maxAccuracyMeters else { return .weakSignal }
        let meters = GeoMath.meters(fromLat: user.coordinate.latitude, fromLng: user.coordinate.longitude,
                                    toLat: merchant.latitude, toLng: merchant.longitude)
        return meters <= maxDistanceMeters ? .ok : .tooFar(meters: Int(meters.rounded()))
    }
}

protocol CheckInRepository: Sendable {
    func merchant(id: String) async throws -> Merchant?
    func hasCheckedIn(userID: String, merchantID: String, since: Date) async throws -> Bool
    /// Devolve o id do check-in criado (referência do XP).
    func create(userID: String, merchantID: String) async throws -> String
}

struct SupabaseCheckInRepository: CheckInRepository {
    let client: SupabaseClient

    private struct IDRow: Decodable {
        let id: String?
        enum CodingKeys: String, CodingKey { case id }
        init(from decoder: Decoder) throws { id = try decoder.container(keyedBy: CodingKeys.self).lenientString(.id) }
    }

    private struct NewCheckIn: Encodable { let user_id: String; let merchant_id: String }

    func merchant(id: String) async throws -> Merchant? {
        let rows: [Lossy<Merchant>] = try await client.from("merchants").select().eq("id", value: id).limit(1).execute().value
        return rows.compactMap(\.value).first
    }

    func hasCheckedIn(userID: String, merchantID: String, since: Date) async throws -> Bool {
        let rows: [Lossy<IDRow>] = try await client.from("merchant_checkins").select("id")
            .eq("user_id", value: userID.lowercased()).eq("merchant_id", value: merchantID)
            .gte("created_at", value: ISO8601DateFormatter().string(from: since)).limit(1).execute().value
        return !rows.isEmpty
    }

    func create(userID: String, merchantID: String) async throws -> String {
        let rows: [IDRow] = try await client.from("merchant_checkins")
            .insert(NewCheckIn(user_id: userID.lowercased(), merchant_id: merchantID)).select("id").execute().value
        guard let id = rows.first?.id else { throw URLError(.badServerResponse) }
        return id
    }
}
