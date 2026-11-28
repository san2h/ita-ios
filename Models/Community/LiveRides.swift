import CoreLocation
import Foundation

/// Papel de quem compartilha a posição na tela "Mapa ao vivo" (mesmos valores do web).
enum LiveMode: String, Codable, Sendable, Equatable {
    case driver
    case passenger

    var opposite: LiveMode { self == .driver ? .passenger : .driver }
    var title: String { self == .driver ? "Motorista" : "Passageiro" }
}

/// Estado publicado no canal `rides_live_channel` (Realtime Presence). Mesmos campos do web:
/// `{ userId, name, type, lat, lng }`, para web e iOS se enxergarem.
struct LiveParticipant: Codable, Sendable, Equatable, Identifiable {
    let userId: String
    let name: String
    let type: LiveMode
    let lat: Double
    let lng: Double

    var id: String { userId }
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: lat, longitude: lng) }

    /// O estado vem de outros aparelhos: nunca confiar nele sem validar.
    var isValid: Bool {
        lat.isFinite && lng.isFinite && (-90.0...90.0).contains(lat) && (-180.0...180.0).contains(lng) && !userId.isEmpty
    }

    /// Normaliza id (minúsculo) e limita o nome exibido.
    var sanitized: LiveParticipant {
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let shown = cleaned.isEmpty ? "Caroneiro" : String(cleaned.prefix(40))
        return LiveParticipant(userId: userId.lowercased(), name: shown, type: type, lat: lat, lng: lng)
    }
}

/// Distância em metros entre dois pontos (haversine, como o web).
enum GeoMath {
    static func meters(fromLat: Double, fromLng: Double, toLat: Double, toLng: Double) -> Double {
        let radius = 6_371_000.0
        let p1 = fromLat * .pi / 180, p2 = toLat * .pi / 180
        let dp = (toLat - fromLat) * .pi / 180, dl = (toLng - fromLng) * .pi / 180
        let a = sin(dp / 2) * sin(dp / 2) + cos(p1) * cos(p2) * sin(dl / 2) * sin(dl / 2)
        return radius * 2 * atan2(sqrt(a), sqrt(1 - a))
    }
}

/// Faixas de proximidade (10 m = chegou; 20/30/40/50/150 m).
enum ProximityLevel: Equatable {
    case arrived
    case within(Int)

    static func level(forMeters meters: Double) -> ProximityLevel? {
        let rounded = meters.rounded()
        if rounded <= 10 { return .arrived }
        for limit in [20, 30, 40, 50, 150] where rounded <= Double(limit) { return .within(limit) }
        return nil
    }

    func message(name: String) -> String {
        switch self {
        case .arrived: return "Você chegou em \(name)!"
        case .within(let meters): return "\(name) está a \(meters) metros!"
        }
    }
}

/// Avisa só quando a faixa muda. Diferenças em relação ao web:
/// - depois de "chegou" não volta para faixas maiores por oscilação de GPS (só zera ao passar de 150 m);
/// - ao se afastar além de 150 m a memória é limpa, então uma nova aproximação avisa de novo.
struct ProximityTracker {
    private var last: [String: ProximityLevel] = [:]

    mutating func update(id: String, meters: Double) -> ProximityLevel? {
        guard let level = ProximityLevel.level(forMeters: meters) else {
            last[id] = nil
            return nil
        }
        if last[id] == .arrived { return nil }
        guard level != last[id] else { return nil }
        last[id] = level
        return level
    }

    mutating func reset() { last = [:] }
}
