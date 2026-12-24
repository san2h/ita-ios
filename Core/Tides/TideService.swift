import Foundation

struct TideEvent: Equatable {
    let date: Date
    let time: String      // "HH:mm" no horário de Itacaré
    let level: Double
    let isHigh: Bool

    var typeName: String { isHigh ? "Alta" : "Baixa" }
}

/// Estado da maré agora (port de `buildMare` do weatherContext.js).
struct TideState: Equatable {
    enum Direction: Equatable { case rising, falling }

    let direction: Direction
    let nextTime: String
    let nextHeight: Double
    /// 0–100, posição aproximada entre a baixa e a alta.
    let percent: Int

    /// Altura aproximada agora, em metros (o inverso do cálculo de `percent`).
    var currentHeight: Double { 0.1 + Double(percent) / 100 * 2.2 }

    var statusName: String { direction == .rising ? "Enchendo" : "Secando" }
}

/// Marés de Itacaré, sem rede: tábua estática de jul/ago de 2026 (do app web) e, fora dela,
/// cálculo harmônico aproximado (lua + M2), o mesmo `gerarEventosMareHarmonicos` do web.
/// A camada TideCheck do web (API paga com chave) não entra no app: a chave não pode ficar no aplicativo.
/// Fora da tábua os horários são uma ESTIMATIVA, não previsão oficial.
enum TideCalculator {
    static let timeZone = TimeZone(identifier: "America/Bahia")!

    private static let lunarMonth = 29.530588 * 86_400.0           // s
    private static let m2Period = 12.4206012 * 3_600.0             // s
    private static let knownNewMoon = 947_182_440.0                // 2000-01-06T18:14Z
    private static let phaseOffset = 1.95 * 3_600.0                // s

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    /// Nível estimado (m) num instante, em segundos desde 1970 (`getTidalLevelFallback`).
    static func harmonicLevel(at seconds: Double) -> Double {
        let phase = ((seconds - knownNewMoon).truncatingRemainder(dividingBy: lunarMonth)) / lunarMonth
        let amplitude = 0.75 + 0.40 * cos(phase * 2 * .pi)
        let m2 = ((seconds - phaseOffset).truncatingRemainder(dividingBy: m2Period)) / m2Period
        return 1.15 + amplitude * cos(m2 * 2 * .pi)
    }

    static func timeText(_ date: Date) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }

    /// `true` quando o dia está na tábua estática; senão os horários são estimativa harmônica.
    static func hasTable(on day: Date) -> Bool {
        let comps = calendar.dateComponents([.year, .month, .day], from: day)
        guard comps.year == TideTable.year, let month = comps.month, let dom = comps.day else { return false }
        return !(TideTable.days[String(format: "%02d-%02d", month, dom)] ?? []).isEmpty
    }

    /// Altas e baixas do dia (a data é interpretada no fuso de Itacaré).
    static func events(on day: Date) -> [TideEvent] {
        let calendar = calendar
        let comps = calendar.dateComponents([.year, .month, .day], from: day)
        if comps.year == TideTable.year,
           let month = comps.month, let dom = comps.day,
           let entries = TideTable.days[String(format: "%02d-%02d", month, dom)], !entries.isEmpty {
            return entries.compactMap { entry -> TideEvent? in
                let hm = entry.time.split(separator: ":").compactMap { Int($0) }
                guard hm.count == 2,
                      let date = calendar.date(from: DateComponents(
                        year: comps.year, month: month, day: dom, hour: hm[0], minute: hm[1]))
                else { return nil }
                return TideEvent(date: date, time: entry.time, level: entry.level, isHigh: entry.isHigh)
            }
        }
        return harmonicEvents(on: day)
    }

    /// Passo de 5 min, detectando a virada de subida para descida (e vice-versa).
    static func harmonicEvents(on day: Date) -> [TideEvent] {
        let start = calendar.startOfDay(for: day).timeIntervalSince1970
        var events: [TideEvent] = []
        var rising = harmonicLevel(at: start) > harmonicLevel(at: start - 60)
        for minute in stride(from: 0, through: 24 * 60, by: 5) {
            let t = start + Double(minute) * 60
            let level = harmonicLevel(at: t)
            let nowRising = harmonicLevel(at: t + 60) > level
            if rising != nowRising {
                let date = Date(timeIntervalSince1970: t)
                events.append(TideEvent(date: date, time: timeText(date),
                                        level: (level * 10).rounded() / 10, isHigh: rising))
                rising = nowRising
            }
        }
        return events
    }

    /// Estado agora, usando ontem, hoje e amanhã (port de `buscarMare` + `buildMare`).
    static func state(at now: Date = Date()) -> TideState? {
        let calendar = calendar
        let today = calendar.startOfDay(for: now)
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: today),
              let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) else { return nil }
        let all = (events(on: yesterday) + events(on: today) + events(on: tomorrow)).sorted { $0.date < $1.date }
        return state(from: all, now: now)
    }

    static func state(from events: [TideEvent], now: Date) -> TideState? {
        guard !events.isEmpty else { return nil }
        guard let nextIndex = events.firstIndex(where: { $0.date > now }), nextIndex > 0 else {
            let last = events[events.count - 1]
            return TideState(direction: last.isHigh ? .rising : .falling, nextTime: last.time,
                             nextHeight: (last.level * 10).rounded() / 10, percent: 50)
        }
        let previous = events[nextIndex - 1]
        let next = events[nextIndex]
        let progress = now.timeIntervalSince(previous.date) / next.date.timeIntervalSince(previous.date)
        let smooth = (1 - cos(.pi * progress)) / 2
        let level = previous.level + (next.level - previous.level) * smooth
        let percent = min(max(((level - 0.1) / 2.2) * 100, 0), 100)
        return TideState(direction: next.isHigh ? .rising : .falling, nextTime: next.time,
                         nextHeight: (next.level * 10).rounded() / 10, percent: Int(percent.rounded()))
    }
}
