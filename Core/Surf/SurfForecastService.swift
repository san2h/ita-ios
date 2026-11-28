import Foundation

/// Previsão horária de 7 dias de um pico, já no fuso de Itacaré.
struct SurfSpotForecast: Equatable {
    struct Hour: Equatable {
        /// "2026-11-28T14:00" (horário local de Itacaré).
        let time: String
        var waveHeight: Double?
        var swellHeight: Double?
        var wavePeriod: Double?
        var swellPeriod: Double?
        var swellDirection: Double?
        var seaTemperature: Double?
        var airTemperature: Double?
        var windKnots: Double?
        var windDirection: Double?
        var gustKnots: Double?
    }

    let hours: [Hour]

    /// Condições de um dia: hora atual se for hoje, meio-dia nos demais (regra do web).
    /// Sem a hora na resposta devolve `nil` (o web caía no índice 0 e mostrava dado de outro dia).
    func snapshot(dayKey: String, hour: Int) -> SurfForecast? {
        let prefix = String(format: "%@T%02d", dayKey, hour)
        guard let h = hours.first(where: { $0.time.hasPrefix(prefix) }) else { return nil }
        return SurfForecast(
            waveHeight: h.waveHeight,
            swellHeight: h.swellHeight,
            period: h.swellPeriod ?? h.wavePeriod,
            swellDirection: h.swellDirection,
            windKnots: h.windKnots,
            gustKnots: h.gustKnots,
            windDirection: h.windDirection,
            airTemperature: h.airTemperature,
            waterTemperature: h.seaTemperature)
    }
}

protocol SurfForecasting: Sendable {
    /// `nil` quando a rede falha ou a resposta é inválida.
    func forecast(for spot: SurfSpot) async -> SurfSpotForecast?
}

/// Open-Meteo marine + forecast para a coordenada de cada pico (mesmos parâmetros do web, mais a temperatura do mar).
actor OpenMeteoSurfService: SurfForecasting {
    private let session: URLSession
    private var cache: [String: (value: SurfSpotForecast, at: Date)] = [:]
    private let cacheLifetime: TimeInterval = 15 * 60

    init(session: URLSession = .shared) {
        self.session = session
    }

    struct MarineResponse: Decodable {
        struct Hourly: Decodable {
            let time: [String]
            let wave_height: [Double?]?
            let wave_period: [Double?]?
            let swell_wave_height: [Double?]?
            let swell_wave_direction: [Double?]?
            let swell_wave_period: [Double?]?
            let sea_surface_temperature: [Double?]?
        }
        let hourly: Hourly?
    }

    struct WeatherResponse: Decodable {
        struct Hourly: Decodable {
            let time: [String]
            let temperature_2m: [Double?]?
            let wind_speed_10m: [Double?]?
            let wind_direction_10m: [Double?]?
            let wind_gusts_10m: [Double?]?
        }
        let hourly: Hourly?
    }

    func forecast(for spot: SurfSpot) async -> SurfSpotForecast? {
        if let cached = cache[spot.id], Date().timeIntervalSince(cached.at) < cacheLifetime { return cached.value }
        async let marine = fetch(MarineResponse.self, url: Self.marineURL(for: spot))
        async let weather = fetch(WeatherResponse.self, url: Self.weatherURL(for: spot))
        let (m, w) = await (marine, weather)
        guard let result = Self.merge(marine: m?.hourly, weather: w?.hourly) else { return nil }
        cache[spot.id] = (result, Date())
        return result
    }

    // MARK: Montagem (pura, testável)

    static func marineURL(for spot: SurfSpot) -> String {
        "https://marine-api.open-meteo.com/v1/marine?latitude=\(spot.latitude)&longitude=\(spot.longitude)"
            + "&hourly=wave_height,wave_period,swell_wave_height,swell_wave_direction,swell_wave_period,sea_surface_temperature"
            + "&timezone=America%2FBahia&forecast_days=7"
    }

    static func weatherURL(for spot: SurfSpot) -> String {
        "https://api.open-meteo.com/v1/forecast?latitude=\(spot.latitude)&longitude=\(spot.longitude)"
            + "&hourly=temperature_2m,wind_speed_10m,wind_direction_10m,wind_gusts_10m&windspeed_unit=kn"
            + "&timezone=America%2FBahia&forecast_days=7"
    }

    static func merge(marine: MarineResponse.Hourly?, weather: WeatherResponse.Hourly?) -> SurfSpotForecast? {
        guard marine != nil || weather != nil else { return nil }
        func value(_ array: [Double?]?, _ index: Int) -> Double? {
            guard let array, index < array.count else { return nil }
            return array[index]
        }
        var byTime: [String: SurfSpotForecast.Hour] = [:]
        for (i, time) in (marine?.time ?? []).enumerated() {
            byTime[time] = SurfSpotForecast.Hour(
                time: time,
                waveHeight: value(marine?.wave_height, i), swellHeight: value(marine?.swell_wave_height, i),
                wavePeriod: value(marine?.wave_period, i), swellPeriod: value(marine?.swell_wave_period, i),
                swellDirection: value(marine?.swell_wave_direction, i), seaTemperature: value(marine?.sea_surface_temperature, i))
        }
        for (i, time) in (weather?.time ?? []).enumerated() {
            var hour = byTime[time] ?? SurfSpotForecast.Hour(time: time)
            hour.airTemperature = value(weather?.temperature_2m, i)
            hour.windKnots = value(weather?.wind_speed_10m, i)
            hour.windDirection = value(weather?.wind_direction_10m, i)
            hour.gustKnots = value(weather?.wind_gusts_10m, i)
            byTime[time] = hour
        }
        let hours = byTime.values.sorted { $0.time < $1.time }
        return hours.isEmpty ? nil : SurfSpotForecast(hours: hours)
    }

    private func fetch<T: Decodable>(_ type: T.Type, url: String) async -> T? {
        guard let url = URL(string: url) else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        do {
            let (data, response) = try await session.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            return nil
        }
    }
}
