import Foundation

/// Dados do gráfico de maré do dia (port de `buildTideChartData` do SurfForecastTab.jsx).
/// O gráfico só existe com pelo menos 2 pontos: quem desenha trata `TideChartData?` com `if let`
/// (a versão web quebrava com tela branca ao acessar `chartData.nowLevel` antes de carregar).
struct TideChartData: Equatable {
    struct Point: Equatable {
        let hour: Double   // horas desde 00:00 do dia exibido (ontem < 0, amanhã > 24)
        let level: Double
        let time: String
        let isHigh: Bool
    }

    static let levelRange: ClosedRange<Double> = 0...2.4

    let points: [Point]
    /// Horário atual em horas decimais (só quando o dia exibido é hoje).
    let nowHour: Double?

    init?(yesterday: [TideEvent], today: [TideEvent], tomorrow: [TideEvent], nowHour: Double?) {
        func points(_ events: [TideEvent], shift: Double) -> [Point] {
            events.map { Point(hour: Self.decimalHours($0.time) + shift, level: $0.level, time: $0.time, isHigh: $0.isHigh) }
        }
        let all = (points(yesterday, shift: -24) + points(today, shift: 0) + points(tomorrow, shift: 24))
            .sorted { $0.hour < $1.hour }
        guard all.count >= 2 else { return nil }
        self.points = all
        self.nowHour = nowHour
    }

    /// Altas/baixas do dia exibido (marcadores do gráfico).
    var todayMarkers: [Point] { points.filter { $0.hour >= 0 && $0.hour < 24 } }

    /// Interpolação em cosseno entre extremos (como o web).
    func level(at hour: Double) -> Double {
        guard let first = points.first, let last = points.last else { return 0 }
        if hour <= first.hour { return first.level }
        if hour >= last.hour { return last.level }
        var index = 0
        while index < points.count - 1 && points[index + 1].hour <= hour { index += 1 }
        let a = points[index], b = points[index + 1]
        let ratio = (hour - a.hour) / (b.hour - a.hour)
        let eased = (1 - cos(ratio * .pi)) / 2
        return a.level + (b.level - a.level) * eased
    }

    /// Curva do dia: de 00:00 a 24:00, de 15 em 15 min.
    func samples(step: Double = 0.25) -> [(hour: Double, level: Double)] {
        stride(from: 0.0, through: 24.0, by: step).map { ($0, level(at: $0)) }
    }

    var nowLevel: Double? { nowHour.map { level(at: $0) } }

    var isRising: Bool? {
        guard let nowHour else { return nil }
        return level(at: nowHour + 0.05) > level(at: nowHour)
    }

    static func decimalHours(_ time: String) -> Double {
        let parts = time.split(separator: ":").compactMap { Double($0) }
        guard parts.count >= 2 else { return 0 }
        return parts[0] + parts[1] / 60
    }

    /// Hora atual em decimal no fuso de Itacaré.
    static func hourDecimal(of date: Date) -> Double {
        let parts = TideCalculator.calendar.dateComponents([.hour, .minute, .second], from: date)
        return Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60 + Double(parts.second ?? 0) / 3600
    }
}
