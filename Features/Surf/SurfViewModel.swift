import Foundation
import Observation

/// Estado da aba Surf: pico e dia escolhidos, previsão do pico (baixada uma vez) e maré do dia (calculada no aparelho).
@MainActor
@Observable
final class SurfViewModel {
    enum LoadState: Equatable { case idle, loading, loaded, failed }

    private(set) var spot = SurfSpot.defaultSpot
    private(set) var dayOffset = 0
    private(set) var state: LoadState = .idle
    private(set) var spotForecast: SurfSpotForecast?

    private let service: SurfForecasting
    private let now: () -> Date
    private var loadTask: Task<Void, Never>?

    init(service: SurfForecasting, now: @escaping () -> Date = Date.init) {
        self.service = service
        self.now = now
    }

    // MARK: Derivados

    var days: [SurfDay] { SurfDay.next7(from: now()) }
    var selectedDay: SurfDay { days[min(dayOffset, days.count - 1)] }

    /// Condições do pico no dia escolhido; `nil` enquanto carrega ou se a API não trouxe aquele dia.
    var forecast: SurfForecast? {
        guard let spotForecast else { return nil }
        let current = now()
        let hour = dayOffset == 0 ? (TideCalculator.calendar.component(.hour, from: current)) : 12
        return spotForecast.snapshot(dayKey: selectedDay.key, hour: hour)
    }

    var moon: MoonPhase { MoonPhase.phase(on: selectedDay.date) }

    /// Maré do dia escolhido (e dos vizinhos, para a curva continuar nas pontas).
    var tideChart: TideChartData? {
        let calendar = TideCalculator.calendar
        let day = selectedDay.date
        guard let previous = calendar.date(byAdding: .day, value: -1, to: day),
              let next = calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
        let current = now()
        return TideChartData(
            yesterday: TideCalculator.events(on: previous),
            today: TideCalculator.events(on: day),
            tomorrow: TideCalculator.events(on: next),
            nowHour: dayOffset == 0 ? TideChartData.hourDecimal(of: current) : nil)
    }

    /// `true` quando o dia usa a tábua estática; senão é estimativa.
    var tideIsEstimate: Bool { !TideCalculator.hasTable(on: selectedDay.date) }

    // MARK: Ações

    func load() async {
        loadTask?.cancel()
        let spot = self.spot
        state = spotForecast == nil ? .loading : state
        let task = Task { [service, weak self] in
            let result = await service.forecast(for: spot)
            guard let self, !Task.isCancelled, spot == self.spot else { return }
            if let result {
                self.spotForecast = result
                self.state = .loaded
            } else {
                self.spotForecast = nil
                self.state = .failed
            }
        }
        loadTask = task
        await task.value
    }

    func select(spot newSpot: SurfSpot) async {
        guard newSpot != spot else { return }
        spot = newSpot
        spotForecast = nil
        await load()
    }

    func select(dayOffset offset: Int) {
        guard (0..<7).contains(offset) else { return }
        dayOffset = offset
    }
}
