#if DEBUG
import Foundation

/// Previsão fictícia determinística para os prints do CI (só DEBUG). Dia fixo 25/07/2026, que tem tábua de maré.
struct SampleSurfService: SurfForecasting {
    func forecast(for spot: SurfSpot) async -> SurfSpotForecast? {
        var hours: [SurfSpotForecast.Hour] = []
        for day in 25...31 {
            for hour in 0..<24 {
                let swing = sin(Double(hour) / 24 * 2 * .pi)
                hours.append(SurfSpotForecast.Hour(
                    time: String(format: "2026-07-%02dT%02d:00", day, hour),
                    waveHeight: 1.1 + 0.2 * swing, swellHeight: 1.0 + 0.2 * swing, wavePeriod: 9, swellPeriod: 11,
                    swellDirection: 135, seaTemperature: 26.4, airTemperature: 27 + 2 * swing,
                    windKnots: 11 + 3 * swing, windDirection: 80, gustKnots: 15 + 3 * swing))
            }
        }
        return SurfSpotForecast(hours: hours)
    }
}

extension SurfViewModel {
    /// "Agora" fixo: 25/07/2026 10:20 em Itacaré.
    static func sample() -> SurfViewModel {
        let now = TideCalculator.calendar.date(from: DateComponents(year: 2026, month: 7, day: 25, hour: 10, minute: 20))!
        return SurfViewModel(service: SampleSurfService(), now: { now })
    }
}
#endif
