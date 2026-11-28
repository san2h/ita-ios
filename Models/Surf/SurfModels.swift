import Foundation

/// Os 8 picos de Itacaré (`SPOT_COORDINATES` do SurfForecastTab.jsx).
struct SurfSpot: Identifiable, Hashable {
    let name: String
    let latitude: Double
    let longitude: Double
    /// Altura da câmera do mapa de satélite, em metros.
    let mapDistance: Double

    var id: String { name }

    static let all: [SurfSpot] = [
        SurfSpot(name: "Boca da Barra", latitude: -14.2750, longitude: -38.9880, mapDistance: 900),
        SurfSpot(name: "Pontal", latitude: -14.2690, longitude: -38.9925, mapDistance: 900),
        SurfSpot(name: "Corais", latitude: -14.2777, longitude: -38.9826, mapDistance: 900),
        SurfSpot(name: "Resende", latitude: -14.2838, longitude: -38.9841, mapDistance: 400),
        SurfSpot(name: "Tiririca", latitude: -14.2860, longitude: -38.9841, mapDistance: 400),
        SurfSpot(name: "Prainha", latitude: -14.3084, longitude: -38.9865, mapDistance: 400),
        SurfSpot(name: "Engenhoca", latitude: -14.3539, longitude: -38.9999, mapDistance: 900),
        SurfSpot(name: "Jeribucacu", latitude: -14.3446, longitude: -39.0002, mapDistance: 900),
    ]

    static let defaultSpot = all[4] // Tiririca, como no web
}

/// Um dos 7 dias da previsão (chips "Hoje, Amanhã, Qua…").
struct SurfDay: Identifiable, Equatable {
    let offset: Int
    let label: String
    let dateText: String   // dd/MM
    let date: Date
    /// `yyyy-MM-dd` no fuso de Itacaré (chave para achar a hora na resposta da API).
    let key: String

    var id: Int { offset }

    static func next7(from now: Date) -> [SurfDay] {
        let calendar = TideCalculator.calendar
        let weekNames = ["Dom", "Seg", "Ter", "Qua", "Qui", "Sex", "Sáb"]
        let start = calendar.startOfDay(for: now)
        return (0..<7).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: start) else { return nil }
            let parts = calendar.dateComponents([.year, .month, .day, .weekday], from: date)
            let label = offset == 0 ? "Hoje" : offset == 1 ? "Amanhã" : weekNames[(parts.weekday ?? 1) - 1]
            let day = parts.day ?? 1, month = parts.month ?? 1
            return SurfDay(offset: offset, label: label, dateText: String(format: "%02d/%02d", day, month), date: date,
                           key: String(format: "%04d-%02d-%02d", parts.year ?? 0, month, day))
        }
    }
}

/// Condições de um pico num dia/hora. Tudo opcional: dado ausente aparece como "—", nunca como número inventado
/// (o web preenchia 0,8 m e água a 26 °C quando a API falhava).
struct SurfForecast: Equatable {
    var waveHeight: Double?        // m
    var swellHeight: Double?       // m
    var period: Double?            // s
    var swellDirection: Double?    // graus
    var windKnots: Double?
    var gustKnots: Double?
    var windDirection: Double?
    var airTemperature: Double?
    var waterTemperature: Double?

    enum WindLevel: Equatable { case light, moderate, strong }

    var windKmh: Double? { windKnots.map { $0 * 1.852 } }

    /// Mesma régua de cores do web: ≥ 20 km/h forte, ≥ 10 moderado.
    var windLevel: WindLevel? {
        guard let kmh = windKmh else { return nil }
        return kmh >= 20 ? .strong : kmh >= 10 ? .moderate : .light
    }

    /// "0.5 ~ 1.0m" etc. (faixas do web).
    var waveRangeText: String? {
        guard let h = waveHeight else { return nil }
        if h >= 1.5 { return "> 1.5m" }
        if h >= 1.0 { return "1.0 ~ 1.5m" }
        if h >= 0.5 { return "0.5 ~ 1.0m" }
        return "0.3 ~ 0.5m"
    }

    var swellFeetText: String? {
        guard let meters = swellHeight ?? waveHeight else { return nil }
        return String(format: "%.1fft", meters * 3.28084)
    }

    var periodText: String? { period.map { "\(Int($0.rounded()))s" } }
    var swellCardinal: String? { swellDirection.map(Self.cardinal) }
    var windCardinal: String? { windDirection.map(Self.cardinal) }
    var windText: String? { windKnots.map { "\(Int($0.rounded()))kn" } }
    var gustText: String? { gustKnots.map { "\(Int($0.rounded()))" } }
    var airText: String? { airTemperature.map { "\(Int($0.rounded()))°C" } }
    var waterText: String? { waterTemperature.map { "\(Int($0.rounded()))°C" } }

    var isEmpty: Bool {
        waveHeight == nil && swellHeight == nil && period == nil && windKnots == nil && airTemperature == nil
    }

    static func cardinal(_ degrees: Double) -> String {
        let names = ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE", "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW"]
        let index = Int((degrees / 22.5).rounded()) % 16
        return names[(index + 16) % 16]
    }
}

/// Fases da lua (8 fases do `getMoonPhase` do SurfForecastTab.jsx).
enum MoonPhase: String, CaseIterable {
    case new = "Nova"
    case waxingCrescent = "Crescente"
    case firstQuarter = "Quarto Crescente"
    case waxingGibbous = "Crescente Gibosa"
    case full = "Cheia"
    case waningGibbous = "Minguante Gibosa"
    case lastQuarter = "Quarto Minguante"
    case waningCrescent = "Minguante"

    static func phase(on date: Date) -> MoonPhase {
        let knownNewMoon = 947_182_440.0 // 2000-01-06T18:14Z
        let cycle = 29.53058770576
        let days = (date.timeIntervalSince1970 - knownNewMoon) / 86_400
        var fraction = days.truncatingRemainder(dividingBy: cycle) / cycle
        if fraction < 0 { fraction += 1 }
        switch fraction {
        case ..<0.03, 0.97...: return .new
        case ..<0.22: return .waxingCrescent
        case ..<0.28: return .firstQuarter
        case ..<0.47: return .waxingGibbous
        case ..<0.53: return .full
        case ..<0.72: return .waningGibbous
        case ..<0.78: return .lastQuarter
        default: return .waningCrescent
        }
    }

    /// Símbolo SF equivalente.
    var symbol: String {
        switch self {
        case .new: "moonphase.new.moon"
        case .waxingCrescent: "moonphase.waxing.crescent"
        case .firstQuarter: "moonphase.first.quarter"
        case .waxingGibbous: "moonphase.waxing.gibbous"
        case .full: "moonphase.full.moon"
        case .waningGibbous: "moonphase.waning.gibbous"
        case .lastQuarter: "moonphase.last.quarter"
        case .waningCrescent: "moonphase.waning.crescent"
        }
    }
}
