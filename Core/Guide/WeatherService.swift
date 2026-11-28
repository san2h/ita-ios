import Foundation

/// Condições atuais do mar/tempo na Tiririca (ponto de referência do app web).
struct SeaConditions: Equatable {
    var waveHeight: Double
    var wavePeriod: Int
    var swellDirection: String
    var swellDegrees: Double
    var energyKJ: Int
    var windKnots: Int
    var windDirection: String
    var windDegrees: Double
    var airTemperature: Int
    var condition: String
    var moonPhase: String
    var tide: TideState?
    var updatedAt: Date
}

/// Previsão de um dia (médias/máximos das horas do dia).
struct SeaDayForecast: Equatable {
    var date: String          // yyyy-MM-dd
    var weekday: String       // dom, seg, ...
    var offset: Int           // 0 = hoje
    var waveAverage: Double?
    var waveMax: Double?
    var periodAverage: Int?
    var swellDirection: String?
    var windAverage: Int?
    var windDirection: String?
    var condition: String?
    var tides: [TideEvent] = []
}

protocol WeatherServicing: Sendable {
    func current() async -> SeaConditions?
    func forecast(days: Int) async -> [SeaDayForecast]
}

/// Open-Meteo (marine + forecast), mesmos parâmetros do `weatherContext.js`.
/// Maré vem de `TideCalculator` (tábua estática + cálculo harmônico, sem rede).
final class OpenMeteoWeatherService: WeatherServicing, @unchecked Sendable {
    static let latitude = -14.2860
    static let longitude = -38.9841

    private let session: URLSession
    private let lock = NSLock()
    private var cachedCurrent: (value: SeaConditions, at: Date)?
    private var cachedForecast: (value: [SeaDayForecast], at: Date)?

    init(session: URLSession = .shared) {
        self.session = session
    }

    // MARK: Respostas da API

    struct MarineResponse: Decodable {
        struct Hourly: Decodable {
            let time: [String]
            let wave_height: [Double?]?
            let wave_period: [Double?]?
            let swell_wave_direction: [Double?]?
            let swell_wave_period: [Double?]?
        }
        let hourly: Hourly?
        let utc_offset_seconds: Int?
    }

    struct ForecastResponse: Decodable {
        struct Hourly: Decodable {
            let time: [String]
            let temperature_2m: [Double?]?
            let weather_code: [Int?]?
            let wind_speed_10m: [Double?]?
            let wind_direction_10m: [Double?]?
        }
        let hourly: Hourly?
        let utc_offset_seconds: Int?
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

    private func marineURL(days: Int?) -> String {
        var url = "https://marine-api.open-meteo.com/v1/marine?latitude=\(Self.latitude)&longitude=\(Self.longitude)"
        url += "&hourly=wave_height,wave_period,swell_wave_direction,swell_wave_period&timezone=auto"
        if let days { url += "&forecast_days=\(days)" }
        return url
    }

    private func weatherURL(days: Int?) -> String {
        var url = "https://api.open-meteo.com/v1/forecast?latitude=\(Self.latitude)&longitude=\(Self.longitude)"
        url += "&hourly=temperature_2m,weather_code,wind_speed_10m,wind_direction_10m&windspeed_unit=kn&timezone=auto"
        if let days { url += "&forecast_days=\(days)" }
        return url
    }

    // MARK: Atual

    func current() async -> SeaConditions? {
        if let cached = lockedCurrent(), Date().timeIntervalSince(cached.at) < 30 * 60 { return cached.value }
        async let marine = fetch(MarineResponse.self, url: marineURL(days: nil))
        async let weather = fetch(ForecastResponse.self, url: weatherURL(days: nil))
        let (m, w) = await (marine, weather)
        guard m != nil || w != nil else { return nil }

        let now = Date()
        let index = Self.hourIndex(times: m?.hourly?.time ?? w?.hourly?.time ?? [],
                                   offsetSeconds: m?.utc_offset_seconds ?? w?.utc_offset_seconds ?? 0,
                                   now: now)
        let height = Self.value(m?.hourly?.wave_height, index) ?? 1.2
        let period = Self.value(m?.hourly?.swell_wave_period, index) ?? Self.value(m?.hourly?.wave_period, index) ?? 10
        let swell = Self.value(m?.hourly?.swell_wave_direction, index) ?? 135
        let wind = Self.value(w?.hourly?.wind_speed_10m, index) ?? 8
        let windDegrees = Self.value(w?.hourly?.wind_direction_10m, index) ?? 45
        let temperature = Self.value(w?.hourly?.temperature_2m, index) ?? 27
        let code = Self.intValue(w?.hourly?.weather_code, index) ?? 0

        let result = SeaConditions(
            waveHeight: (height * 10).rounded() / 10,
            wavePeriod: Int(period.rounded()),
            swellDirection: Self.cardinal(swell),
            swellDegrees: swell,
            energyKJ: Int((height * height * period * 35).rounded()),
            windKnots: Int(wind.rounded()),
            windDirection: Self.cardinal(windDegrees),
            windDegrees: windDegrees,
            airTemperature: Int(temperature.rounded()),
            condition: Self.conditionText(code),
            moonPhase: Self.moonPhase(now),
            tide: TideCalculator.state(at: now),
            updatedAt: now
        )
        lockedSet(current: result)
        return result
    }

    // MARK: Previsão

    func forecast(days: Int = 7) async -> [SeaDayForecast] {
        if let cached = lockedForecast(), Date().timeIntervalSince(cached.at) < 2 * 60 * 60 { return cached.value }
        async let marine = fetch(MarineResponse.self, url: marineURL(days: days))
        async let weather = fetch(ForecastResponse.self, url: weatherURL(days: days))
        let (m, w) = await (marine, weather)
        guard let mh = m?.hourly, let wh = w?.hourly else { return [] }

        let result = Self.buildForecast(
            marine: mh, weather: wh,
            offsetSeconds: m?.utc_offset_seconds ?? 0, now: Date()
        )
        if !result.isEmpty { lockedSet(forecast: result) }
        return result
    }

    static func buildForecast(
        marine: MarineResponse.Hourly, weather: ForecastResponse.Hourly,
        offsetSeconds: Int, now: Date
    ) -> [SeaDayForecast] {
        struct Bucket {
            var waves: [Double] = [], periods: [Double] = [], swell: [Double] = []
            var wind: [Double] = [], windDeg: [Double] = [], codes: [Int] = []
        }
        var order: [String] = []
        var buckets: [String: Bucket] = [:]

        for (i, time) in marine.time.enumerated() {
            let day = String(time.prefix(10))
            if buckets[day] == nil { buckets[day] = Bucket(); order.append(day) }
            if let v = value(marine.wave_height, i) { buckets[day]?.waves.append(v) }
            if let v = value(marine.swell_wave_period, i) ?? value(marine.wave_period, i) { buckets[day]?.periods.append(v) }
            if let v = value(marine.swell_wave_direction, i) { buckets[day]?.swell.append(v) }
            if let v = value(weather.wind_speed_10m, i) { buckets[day]?.wind.append(v) }
            if let v = value(weather.wind_direction_10m, i) { buckets[day]?.windDeg.append(v) }
            if let v = intValue(weather.weather_code, i) { buckets[day]?.codes.append(v) }
        }

        let today = localDay(now, offsetSeconds: offsetSeconds)
        return order.sorted().compactMap { day -> SeaDayForecast? in
            guard let bucket = buckets[day] else { return nil }
            func average(_ values: [Double]) -> Double? {
                values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
            }
            func mode(_ values: [Double]) -> Double? {
                let rounded = values.map { ($0 / 45).rounded() * 45 }
                var counts: [Double: Int] = [:]
                rounded.forEach { counts[$0, default: 0] += 1 }
                return counts.max { $0.value < $1.value }?.key
            }
            let codeMode: Int? = {
                var counts: [Int: Int] = [:]
                bucket.codes.forEach { counts[$0, default: 0] += 1 }
                return counts.max { $0.value < $1.value }?.key
            }()
            let swell = mode(bucket.swell)
            let windDirection = mode(bucket.windDeg)
            return SeaDayForecast(
                date: day,
                weekday: weekday(of: day),
                offset: dayDifference(from: today, to: day),
                waveAverage: average(bucket.waves).map { ($0 * 10).rounded() / 10 },
                waveMax: bucket.waves.max().map { ($0 * 10).rounded() / 10 },
                periodAverage: average(bucket.periods).map { Int($0.rounded()) },
                swellDirection: swell.map(cardinal),
                windAverage: average(bucket.wind).map { Int($0.rounded()) },
                windDirection: windDirection.map(cardinal),
                condition: codeMode.map(conditionText),
                tides: tideEvents(for: day)
            )
        }
    }

    // MARK: Utilidades puras (testáveis)

    /// Marés do dia "yyyy-MM-dd" (meio-dia no fuso de Itacaré, para cair no dia certo).
    static func tideEvents(for day: String) -> [TideEvent] {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3,
              let noon = TideCalculator.calendar.date(from: DateComponents(
                year: parts[0], month: parts[1], day: parts[2], hour: 12)) else { return [] }
        return TideCalculator.events(on: noon)
    }

    static func value(_ array: [Double?]?, _ index: Int) -> Double? {
        guard let array, array.indices.contains(index) else { return nil }
        return array[index]
    }

    static func intValue(_ array: [Int?]?, _ index: Int) -> Int? {
        guard let array, array.indices.contains(index) else { return nil }
        return array[index]
    }

    static func cardinal(_ degrees: Double) -> String {
        let names = ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE", "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW"]
        let index = Int((degrees / 22.5).rounded()) % 16
        return names[(index + 16) % 16]
    }

    static func conditionText(_ code: Int) -> String {
        switch code {
        case 0: "Ensolarado"
        case 1, 2, 3: "Parc. Nublado"
        case 45, 48: "Nevoeiro"
        case 51, 53, 55, 61, 63, 65, 80, 81, 82: "Chuvoso"
        case 95, 96, 99: "Trovoadas"
        default: "Ensolarado"
        }
    }

    /// Mesma aproximação do `getMoonPhase` do web (lua nova de referência em 2000-01-06).
    static func moonPhase(_ date: Date) -> String {
        let knownNewMoon = 947_182_440.0 // 2000-01-06T18:14:00Z
        let days = (date.timeIntervalSince1970 - knownNewMoon) / 86_400
        let cycle = 29.53058770576
        var phase = days.truncatingRemainder(dividingBy: cycle) / cycle
        if phase < 0 { phase += 1 }
        if phase < 0.03 || phase > 0.97 { return "Nova" }
        if phase < 0.28 { return "Crescente" }
        if phase < 0.53 { return "Cheia" }
        return "Minguante"
    }

    /// Índice da hora atual na lista `time` ("2026-11-28T14:00", no fuso do local).
    static func hourIndex(times: [String], offsetSeconds: Int, now: Date) -> Int {
        let local = now.addingTimeInterval(TimeInterval(offsetSeconds))
        let prefix = hourPrefix(local)
        return times.firstIndex { $0.hasPrefix(prefix) } ?? 0
    }

    private static func utcFormatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = format
        return formatter
    }

    private static func hourPrefix(_ shifted: Date) -> String { utcFormatter("yyyy-MM-dd'T'HH").string(from: shifted) }

    static func localDay(_ now: Date, offsetSeconds: Int) -> String {
        utcFormatter("yyyy-MM-dd").string(from: now.addingTimeInterval(TimeInterval(offsetSeconds)))
    }

    static func weekday(of day: String) -> String {
        guard let date = utcFormatter("yyyy-MM-dd").date(from: day) else { return "?" }
        let names = ["dom", "seg", "ter", "qua", "qui", "sex", "sab"]
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return names[calendar.component(.weekday, from: date) - 1]
    }

    static func dayDifference(from: String, to: String) -> Int {
        let formatter = utcFormatter("yyyy-MM-dd")
        guard let a = formatter.date(from: from), let b = formatter.date(from: to) else { return 0 }
        return Int((b.timeIntervalSince(a) / 86_400).rounded())
    }

    // MARK: Texto para o prompt (mesmo formato do web)

    static func promptText(for conditions: SeaConditions) -> String {
        let iso = ISO8601DateFormatter().string(from: conditions.updatedAt)
        return [
            "## CONDICOES ATUAIS DO MAR - Tiririca, Itacare (\(iso))",
            "- Ondas: \(conditions.waveHeight)m, periodo \(conditions.wavePeriod)s, swell \(conditions.swellDirection)",
            "- Vento: \(conditions.windKnots)kt \(conditions.windDirection)",
            "- Tempo: \(conditions.airTemperature)C, \(conditions.condition)",
            tideLine(conditions.tide),
            "- Fase da lua: \(conditions.moonPhase)",
            "",
            "REGRA: ondas, vento, clima e mare usam os dados acima com precisao numerica. Nao invente valores fora desses dados.",
            "Se as condicoes estiverem boas para surf (altura 0.8-2m, periodo >=8s, vento <=10kt), diga. Se nao, sugira outra praia ou horario.",
        ].joined(separator: "\n")
    }

    static func tideLine(_ tide: TideState?) -> String {
        guard let tide else {
            return "- Mare: PRECISAO INDISPONIVEL agora. Se o usuario perguntar, diga apenas: \"A previsao de mare nao esta disponivel neste momento.\" NAO invente horarios nem alturas."
        }
        return "- Mare: \(tide.statusName) ate \(tide.nextTime) (~\(tide.nextHeight)m) - estimativa, nao previsao oficial"
    }

    /// Dias incluídos conforme a pergunta (mesma regra do `selecionarDiasPrevisao`).
    static func selectDays(_ days: [SeaDayForecast], question: String) -> [SeaDayForecast] {
        let q = AgentRouter.normalize(question)
        var maxOffset = 0
        if q.range(of: #"semana|7 dias|proximos dias"#, options: .regularExpression) != nil {
            maxOffset = 6
        } else if q.range(of: #"fim de semana|sabado|domingo"#, options: .regularExpression) != nil {
            maxOffset = 6
        } else if q.contains("amanha") {
            maxOffset = 1
        }
        return days.filter { $0.offset >= 0 && $0.offset <= maxOffset }
    }

    static func tideText(_ tides: [TideEvent]) -> String {
        guard !tides.isEmpty else { return "sem dados" }
        return tides.prefix(4).map { "\($0.time) \($0.typeName) \(String(format: "%.1f", $0.level))m" }.joined(separator: ", ")
    }

    static func promptText(for days: [SeaDayForecast]) -> String {
        guard !days.isEmpty else { return "" }
        let lines = days.map { day -> String in
            let height = day.waveAverage.map { "\($0)m (max \(day.waveMax ?? $0)m)" } ?? "?"
            let period = day.periodAverage.map { "\($0)s" } ?? "?"
            let wind = day.windAverage.map { "\($0)kt \(day.windDirection ?? "?")" } ?? "?"
            let label = day.offset == 0 ? "HOJE" : day.offset == 1 ? "AMANHA" : day.weekday.uppercased()
            return "- \(label) (\(day.date)): ondas \(height), periodo \(period), swell \(day.swellDirection ?? "?") | vento \(wind) | \(day.condition ?? "?") | mare: \(tideText(day.tides))"
        }
        return ([
            "## PREVISAO DE SURF - PROXIMOS 7 DIAS (Tiririca, Itacare)",
        ] + lines + [
            "",
            "REGRA DE PREVISAO: quando o usuario perguntar sobre \"amanha\", \"fim de semana\",",
            "\"qual o melhor dia\", \"como vai estar sabado\" etc., use a tabela acima.",
            "Para recomendar o \"melhor dia pra surfar\", priorize: altura entre 1.0-2.0m,",
            "periodo >= 10s, vento <= 10kt.",
            "Evite dias com vento > 15kt ou altura < 0.5m.",
            "Se o dia pedido nao estiver na tabela, diga que so tem previsao ate 7 dias.",
        ]).joined(separator: "\n")
    }

    // MARK: Cache (acesso protegido por lock)

    private func lockedCurrent() -> (value: SeaConditions, at: Date)? { lock.lock(); defer { lock.unlock() }; return cachedCurrent }
    private func lockedForecast() -> (value: [SeaDayForecast], at: Date)? { lock.lock(); defer { lock.unlock() }; return cachedForecast }
    private func lockedSet(current: SeaConditions) { lock.lock(); cachedCurrent = (current, Date()); lock.unlock() }
    private func lockedSet(forecast: [SeaDayForecast]) { lock.lock(); cachedForecast = (forecast, Date()); lock.unlock() }
}
