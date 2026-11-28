import XCTest
@testable import Itacare

private func bahia(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0) -> Date {
    TideCalculator.calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
}

final class SurfModelsTests: XCTestCase {
    func testEightSpotsWithTiriricaAsDefault() {
        XCTAssertEqual(SurfSpot.all.count, 8)
        XCTAssertEqual(SurfSpot.defaultSpot.name, "Tiririca")
        XCTAssertEqual(Set(SurfSpot.all.map(\.name)).count, 8)
        XCTAssertEqual(SurfSpot.all.first { $0.name == "Pontal" }?.latitude, -14.2690)
    }

    func testNext7Days() {
        let days = SurfDay.next7(from: bahia(2026, 7, 25, 22, 30))
        XCTAssertEqual(days.count, 7)
        XCTAssertEqual(days[0].label, "Hoje")
        XCTAssertEqual(days[1].label, "Amanhã")
        XCTAssertEqual(days[0].dateText, "25/07")
        XCTAssertEqual(days[0].key, "2026-07-25")
        XCTAssertEqual(days[2].label, "Seg")   // 27/07/2026 é segunda
        XCTAssertEqual(days[6].dateText, "31/07")
    }

    func testNext7DaysCrossesMonthAndYear() {
        let days = SurfDay.next7(from: bahia(2026, 12, 29))
        XCTAssertEqual(days[3].key, "2027-01-01")
        XCTAssertEqual(days[3].dateText, "01/01")
    }

    func testWaveRanges() {
        func text(_ h: Double) -> String? { SurfForecast(waveHeight: h).waveRangeText }
        XCTAssertEqual(text(0.2), "0.3 ~ 0.5m")
        XCTAssertEqual(text(0.5), "0.5 ~ 1.0m")
        XCTAssertEqual(text(1.0), "1.0 ~ 1.5m")
        XCTAssertEqual(text(1.5), "> 1.5m")
        XCTAssertNil(SurfForecast().waveRangeText)
    }

    func testWindLevelsFollowWebThresholds() {
        XCTAssertEqual(SurfForecast(windKnots: 3).windLevel, .light)       // 5.5 km/h
        XCTAssertEqual(SurfForecast(windKnots: 6).windLevel, .moderate)    // 11 km/h
        XCTAssertEqual(SurfForecast(windKnots: 11).windLevel, .strong)     // 20.4 km/h
        XCTAssertNil(SurfForecast().windLevel)
    }

    func testMissingDataStaysMissing() {
        let empty = SurfForecast()
        XCTAssertTrue(empty.isEmpty)
        XCTAssertNil(empty.waterText)
        XCTAssertNil(empty.periodText)
        XCTAssertNil(empty.swellFeetText)
        let full = SurfForecast(waveHeight: 1.0, swellHeight: 0.9, period: 10.4, swellDirection: 135, windKnots: 11.2,
                                gustKnots: 14, windDirection: 90, airTemperature: 26.6, waterTemperature: 25.5)
        XCTAssertEqual(full.periodText, "10s")
        XCTAssertEqual(full.swellCardinal, "SE")
        XCTAssertEqual(full.windCardinal, "E")
        XCTAssertEqual(full.windText, "11kn")
        XCTAssertEqual(full.airText, "27°C")
        XCTAssertEqual(full.swellFeetText, "3.0ft")
    }

    func testCardinalWraps() {
        XCTAssertEqual(SurfForecast.cardinal(0), "N")
        XCTAssertEqual(SurfForecast.cardinal(359), "N")
        XCTAssertEqual(SurfForecast.cardinal(180), "S")
        XCTAssertEqual(SurfForecast.cardinal(292.5), "WNW")
    }

    func testMoonPhases() {
        let newMoon = Date(timeIntervalSince1970: 947_182_440)
        XCTAssertEqual(MoonPhase.phase(on: newMoon), .new)
        XCTAssertEqual(MoonPhase.phase(on: newMoon.addingTimeInterval(14.77 * 86_400)), .full)
        XCTAssertEqual(MoonPhase.phase(on: newMoon.addingTimeInterval(7.4 * 86_400)), .firstQuarter)
        XCTAssertEqual(MoonPhase.phase(on: newMoon.addingTimeInterval(22.1 * 86_400)), .lastQuarter)
        XCTAssertEqual(MoonPhase.allCases.count, 8)
        XCTAssertEqual(Set(MoonPhase.allCases.map(\.symbol)).count, 8)
    }
}

final class TideChartDataTests: XCTestCase {
    private func event(_ time: String, _ level: Double, _ high: Bool) -> TideEvent {
        TideEvent(date: Date(), time: time, level: level, isHigh: high)
    }

    func testNeedsAtLeastTwoPoints() {
        XCTAssertNil(TideChartData(yesterday: [], today: [], tomorrow: [], nowHour: nil))
        XCTAssertNil(TideChartData(yesterday: [], today: [event("06:00", 2.0, true)], tomorrow: [], nowHour: nil))
        XCTAssertNotNil(TideChartData(yesterday: [], today: [event("06:00", 2.0, true), event("12:00", 0.4, false)], tomorrow: [], nowHour: nil))
    }

    func testCosineInterpolationAndClamping() throws {
        let chart = try XCTUnwrap(TideChartData(yesterday: [], today: [event("06:00", 0.4, false), event("12:00", 2.0, true)],
                                                tomorrow: [], nowHour: nil))
        XCTAssertEqual(chart.level(at: 6), 0.4, accuracy: 0.0001)
        XCTAssertEqual(chart.level(at: 12), 2.0, accuracy: 0.0001)
        XCTAssertEqual(chart.level(at: 9), 1.2, accuracy: 0.0001)   // meio do caminho
        XCTAssertEqual(chart.level(at: 2), 0.4, accuracy: 0.0001)   // antes do primeiro ponto
        XCTAssertEqual(chart.level(at: 20), 2.0, accuracy: 0.0001)  // depois do último
    }

    func testNeighbourDaysShiftHours() throws {
        let chart = try XCTUnwrap(TideChartData(
            yesterday: [event("20:00", 0.5, false)], today: [event("02:00", 2.0, true)], tomorrow: [event("08:00", 0.6, false)],
            nowHour: nil))
        XCTAssertEqual(chart.points.map(\.hour), [-4, 2, 32])
        XCTAssertEqual(chart.todayMarkers.map(\.time), ["02:00"])
    }

    func testSamplesCoverTheWholeDay() throws {
        let chart = try XCTUnwrap(TideChartData(yesterday: [], today: [event("06:00", 0.4, false), event("12:00", 2.0, true)],
                                                tomorrow: [], nowHour: nil))
        let samples = chart.samples()
        XCTAssertEqual(samples.count, 97)
        XCTAssertEqual(samples.first?.hour, 0)
        XCTAssertEqual(samples.last?.hour, 24)
    }

    func testNowFieldsAreOptional() throws {
        let events = [event("06:00", 0.4, false), event("12:00", 2.0, true)]
        let other = try XCTUnwrap(TideChartData(yesterday: [], today: events, tomorrow: [], nowHour: nil))
        XCTAssertNil(other.nowLevel)
        XCTAssertNil(other.isRising)
        let today = try XCTUnwrap(TideChartData(yesterday: [], today: events, tomorrow: [], nowHour: 9))
        XCTAssertEqual(try XCTUnwrap(today.nowLevel), 1.2, accuracy: 0.0001)
        XCTAssertEqual(today.isRising, true)
    }

    func testDecimalHours() {
        XCTAssertEqual(TideChartData.decimalHours("07:30"), 7.5)
        XCTAssertEqual(TideChartData.decimalHours("lixo"), 0)
        XCTAssertEqual(TideChartData.hourDecimal(of: bahia(2026, 7, 25, 10, 30)), 10.5, accuracy: 0.0001)
    }

    func testTableDetection() {
        XCTAssertTrue(TideCalculator.hasTable(on: bahia(2026, 7, 25)))
        XCTAssertFalse(TideCalculator.hasTable(on: bahia(2026, 11, 28)))
        XCTAssertFalse(TideCalculator.hasTable(on: bahia(2027, 7, 25)))
    }
}

final class SurfServiceMergeTests: XCTestCase {
    private func marine() -> OpenMeteoSurfService.MarineResponse.Hourly {
        let json = """
        {"time": ["2026-07-25T10:00", "2026-07-25T11:00"], "wave_height": [1.2, null], "wave_period": [8.0, 8.0],
         "swell_wave_height": [1.0, 1.1], "swell_wave_direction": [135, 140], "swell_wave_period": [null, 11.0],
         "sea_surface_temperature": [26.4, 26.5]}
        """
        return try! JSONDecoder().decode(OpenMeteoSurfService.MarineResponse.Hourly.self, from: Data(json.utf8))
    }

    private func weather() -> OpenMeteoSurfService.WeatherResponse.Hourly {
        let json = """
        {"time": ["2026-07-25T10:00", "2026-07-25T11:00"], "temperature_2m": [27.1, 28.0],
         "wind_speed_10m": [10, 12], "wind_direction_10m": [80, 85], "wind_gusts_10m": [14, 16]}
        """
        return try! JSONDecoder().decode(OpenMeteoSurfService.WeatherResponse.Hourly.self, from: Data(json.utf8))
    }

    func testMergeAndSnapshot() throws {
        let forecast = try XCTUnwrap(OpenMeteoSurfService.merge(marine: marine(), weather: weather()))
        XCTAssertEqual(forecast.hours.count, 2)
        let ten = try XCTUnwrap(forecast.snapshot(dayKey: "2026-07-25", hour: 10))
        XCTAssertEqual(ten.waveHeight, 1.2)
        XCTAssertEqual(ten.period, 8.0)              // sem swell_wave_period: cai para wave_period
        XCTAssertEqual(ten.windKnots, 10)
        XCTAssertEqual(ten.waterTemperature, 26.4)
        let eleven = try XCTUnwrap(forecast.snapshot(dayKey: "2026-07-25", hour: 11))
        XCTAssertNil(eleven.waveHeight)              // null da API vira "sem dado"
        XCTAssertEqual(eleven.period, 11.0)
    }

    func testSnapshotWithoutThatHourIsNil() throws {
        let forecast = try XCTUnwrap(OpenMeteoSurfService.merge(marine: marine(), weather: weather()))
        XCTAssertNil(forecast.snapshot(dayKey: "2026-07-26", hour: 12))
    }

    func testOnlyOneSourceStillWorksAndNoSourceIsNil() throws {
        let onlyWeather = try XCTUnwrap(OpenMeteoSurfService.merge(marine: nil, weather: weather()))
        XCTAssertNil(onlyWeather.snapshot(dayKey: "2026-07-25", hour: 10)?.waveHeight)
        XCTAssertEqual(onlyWeather.snapshot(dayKey: "2026-07-25", hour: 10)?.airTemperature, 27.1)
        XCTAssertNil(OpenMeteoSurfService.merge(marine: nil, weather: nil))
    }

    func testURLsCarrySpotCoordinatesAndParameters() {
        let spot = SurfSpot.all[0]
        let marineURL = OpenMeteoSurfService.marineURL(for: spot)
        XCTAssertTrue(marineURL.contains("latitude=-14.275"))
        XCTAssertTrue(marineURL.contains("sea_surface_temperature"))
        XCTAssertTrue(marineURL.contains("forecast_days=7"))
        XCTAssertNotNil(URL(string: marineURL))
        let weatherURL = OpenMeteoSurfService.weatherURL(for: spot)
        XCTAssertTrue(weatherURL.contains("windspeed_unit=kn"))
        XCTAssertNotNil(URL(string: weatherURL))
    }
}

private struct StubSurfService: SurfForecasting {
    var result: SurfSpotForecast?
    func forecast(for spot: SurfSpot) async -> SurfSpotForecast? { result }
}

@MainActor
final class SurfViewModelTests: XCTestCase {
    private let now = bahia(2026, 7, 25, 10, 20)

    private func forecast() -> SurfSpotForecast {
        SurfSpotForecast(hours: [
            SurfSpotForecast.Hour(time: "2026-07-25T10:00", waveHeight: 1.0),
            SurfSpotForecast.Hour(time: "2026-07-26T12:00", waveHeight: 1.6),
        ])
    }

    private func model(_ result: SurfSpotForecast?) -> SurfViewModel {
        SurfViewModel(service: StubSurfService(result: result), now: { [now] in now })
    }

    func testLoadSuccessAndDaySwitchUsesNoonForOtherDays() async {
        let model = model(forecast())
        XCTAssertNil(model.forecast)
        await model.load()
        XCTAssertEqual(model.state, .loaded)
        XCTAssertEqual(model.forecast?.waveHeight, 1.0)          // hoje: hora atual (10h)
        model.select(dayOffset: 1)
        XCTAssertEqual(model.forecast?.waveHeight, 1.6)          // amanhã: 12h
        model.select(dayOffset: 3)
        XCTAssertNil(model.forecast)                             // dia sem dados na resposta
        model.select(dayOffset: 99)
        XCTAssertEqual(model.dayOffset, 3)                       // fora do intervalo é ignorado
    }

    func testLoadFailure() async {
        let model = model(nil)
        await model.load()
        XCTAssertEqual(model.state, .failed)
        XCTAssertNil(model.forecast)
    }

    func testSelectingAnotherSpotReloads() async {
        let model = model(forecast())
        await model.load()
        await model.select(spot: SurfSpot.all[0])
        XCTAssertEqual(model.spot.name, "Boca da Barra")
        XCTAssertEqual(model.state, .loaded)
    }

    func testTideChartAndEstimateFlag() {
        let model = model(nil)
        XCTAssertNotNil(model.tideChart)
        XCTAssertNotNil(model.tideChart?.nowHour)                // hoje tem "agora"
        XCTAssertFalse(model.tideIsEstimate)                     // 25/07/2026 está na tábua
        model.select(dayOffset: 1)
        XCTAssertNil(model.tideChart?.nowHour)                   // outros dias não
        let later = SurfViewModel(service: StubSurfService(result: nil), now: { bahia(2026, 11, 28) })
        XCTAssertTrue(later.tideIsEstimate)
        XCTAssertNotNil(later.tideChart)
    }

    func testMoonFollowsSelectedDay() {
        let model = model(nil)
        let first = model.moon
        XCTAssertEqual(first, MoonPhase.phase(on: model.selectedDay.date))
    }
}

final class PremiumSectionTests: XCTestCase {
    func testSectionsMatchWebTabsAndHomeShortcuts() {
        XCTAssertEqual(Set(PremiumSection.allCases.map(\.rawValue)),
                       ["marketplace", "rides", "delivery", "services", "clubs", "surf", "salve", "rentals"])
        XCTAssertEqual(Set(PremiumSection.allCases.map(\.rawValue)), Set(QuickAction.all.compactMap(\.premiumTab)))
    }

    func testOnlyDeliveryIsMissing() {
        XCTAssertEqual(PremiumSection.allCases.filter(\.isAvailable).count, 7)
        XCTAssertFalse(PremiumSection.delivery.isAvailable)
    }
}
