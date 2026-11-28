import Foundation

/// Linha da tabela `events` (web: Events.jsx / EventView.jsx).
struct AppEvent: Identifiable, Hashable, Decodable {
    let id: String
    let title: String
    let description: String?
    /// `yyyy-MM-dd`.
    let dateText: String
    let time: String?
    let location: String?
    let category: String
    let imageURL: URL?
    let isFree: Bool
    let price: Double?
    let rewardXP: Int

    enum CodingKeys: String, CodingKey {
        case id, title, description, date, time, location, category, price
        case imageURL = "image_url", isFree = "is_free", rewardXP = "reward_xp"
    }

    init(id: String, title: String, description: String? = nil, dateText: String, time: String? = nil, location: String? = nil,
         category: String = "outro", imageURL: URL? = nil, isFree: Bool = true, price: Double? = nil, rewardXP: Int = 50) {
        self.id = id; self.title = title; self.description = description; self.dateText = dateText; self.time = time
        self.location = location; self.category = category; self.imageURL = imageURL; self.isFree = isFree
        self.price = price; self.rewardXP = rewardXP
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.id), let title = c.lenientString(.title), let date = c.lenientString(.date), date.count >= 10 else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "evento incompleto")
        }
        self.id = id
        self.title = title
        description = c.lenientString(.description)
        dateText = String(date.prefix(10))
        time = c.lenientString(.time)
        location = c.lenientString(.location)
        category = (c.lenientString(.category) ?? "outro").lowercased()
        imageURL = c.lenientString(.imageURL).flatMap { URL(string: $0) }
        let price = c.lenientDouble(.price)
        self.price = price
        isFree = c.lenientBool(.isFree) ?? ((price ?? 0) == 0)
        rewardXP = c.lenientInt(.rewardXP) ?? 50
    }

    /// Data (meia-noite) no fuso de Itacaré.
    var date: Date? { EventCalendar.date(from: dateText) }

    var categoryTitle: String { category.prefix(1).uppercased() + category.dropFirst() }
}

struct EventTicket: Equatable {
    let id: String
    let status: String
    let price: Double

    var isUsed: Bool { status == "used" }
}

enum EventCalendar {
    static let timeZone = TimeZone(identifier: "America/Bahia") ?? .current

    static var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        cal.locale = Locale(identifier: "pt_BR")
        cal.firstWeekday = 1
        return cal
    }

    private static var formatter: DateFormatter {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = timeZone
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }

    static func date(from text: String) -> Date? { formatter.date(from: text) }
    static func text(from date: Date) -> String { formatter.string(from: date) }

    /// Dias do mês, com `nil` de preenchimento até o dia da semana do dia 1 (domingo primeiro, como o web).
    static func grid(for month: Date) -> [Date?] {
        let cal = calendar
        guard let interval = cal.dateInterval(of: .month, for: month),
              let days = cal.range(of: .day, in: .month, for: month) else { return [] }
        let lead = cal.component(.weekday, from: interval.start) - 1
        let list: [Date?] = days.compactMap { cal.date(byAdding: .day, value: $0 - 1, to: interval.start) }
        return Array(repeating: nil, count: lead) + list
    }
}

/// Regras de presença (evento gratuito): QR da placa no local, só no dia do evento.
enum EventCheckInRules {
    /// Aceita o id puro ou `https://itacare.app/event/<id>`.
    static func eventID(fromQR raw: String) -> String? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= 200 else { return nil }
        if text.contains("/") || text.contains(".") {
            let withScheme = text.contains("://") ? text : "https://\(text)"
            guard let url = URL(string: withScheme), let host = url.host?.lowercased(),
                  host == "itacare.app" || host == "www.itacare.app" else { return nil }
            let parts = url.pathComponents.filter { $0 != "/" }
            guard parts.count == 2, ["event", "evento"].contains(parts[0].lowercased()) else { return nil }
            return valid(parts[1])
        }
        return valid(text)
    }

    private static func valid(_ id: String) -> String? {
        guard !id.isEmpty, id.count <= 64, id.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" }) else { return nil }
        return id.lowercased()
    }

    static func isToday(_ event: AppEvent, now: Date = Date()) -> Bool {
        event.dateText == EventCalendar.text(from: now)
    }
}
