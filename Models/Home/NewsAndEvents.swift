import Foundation

struct NewsArticle: Identifiable, Hashable, Decodable {
    let id: String
    var title: String
    var summary: String?
    var category: String?
    var imageURL: String?
    var createdAt: Date?

    enum CodingKeys: String, CodingKey {
        case id, title, summary, category
        case imageURL = "image_url"
        case createdAt = "created_at"
        case createdDate = "created_date"
    }

    init(id: String, title: String, summary: String? = nil, category: String? = nil,
         imageURL: String? = nil, createdAt: Date? = nil) {
        self.id = id
        self.title = title
        self.summary = summary
        self.category = category
        self.imageURL = imageURL
        self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.id) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "Notícia sem id")
        }
        self.id = id
        title = c.lenientString(.title) ?? ""
        summary = c.lenientString(.summary)
        category = c.lenientString(.category)
        imageURL = c.lenientString(.imageURL)
        createdAt = DateParsing.parse(c.lenientString(.createdAt)) ?? DateParsing.parse(c.lenientString(.createdDate))
    }
}

/// Categorias do filtro de notícias (mesmos valores do `NewsSection.jsx`).
enum NewsCategory: String, CaseIterable, Identifiable {
    case all, policial, esportes, eventos, historias

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: "Todos"
        case .policial: "Policial"
        case .esportes: "Esportes"
        case .eventos: "Eventos"
        case .historias: "Histórias"
        }
    }

    var symbol: String {
        switch self {
        case .all: "newspaper.fill"
        case .policial: "shield.fill"
        case .esportes: "trophy.fill"
        case .eventos: "calendar"
        case .historias: "book.fill"
        }
    }

    /// Valor da coluna `category`; `nil` = sem filtro.
    var filterValue: String? { self == .all ? nil : rawValue }
}

struct CityEvent: Identifiable, Hashable, Decodable {
    let id: String
    var title: String
    /// Dia do evento, `yyyy-MM-dd` (como vem da coluna `date`).
    var dateText: String?
    var category: String?
    var location: String?
    var imageURL: String?

    enum CodingKeys: String, CodingKey {
        case id, title, category, location
        case dateText = "date"
        case imageURL = "image_url"
    }

    init(id: String, title: String, dateText: String? = nil, category: String? = nil,
         location: String? = nil, imageURL: String? = nil) {
        self.id = id
        self.title = title
        self.dateText = dateText
        self.category = category
        self.location = location
        self.imageURL = imageURL
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.id) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "Evento sem id")
        }
        self.id = id
        title = c.lenientString(.title) ?? ""
        dateText = c.lenientString(.dateText)
        category = c.lenientString(.category)
        location = c.lenientString(.location)
        imageURL = c.lenientString(.imageURL)
    }

    /// Dia e mês abreviado para o selo do cartão ("28", "nov").
    var badge: (day: String, month: String)? {
        guard let dateText, let date = DateParsing.parse(String(dateText.prefix(10))) else { return nil }
        let calendar = TideCalculator.calendar
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "pt_BR")
        formatter.timeZone = TideCalculator.timeZone
        formatter.dateFormat = "MMM"
        return ("\(calendar.component(.day, from: date))",
                formatter.string(from: date).replacingOccurrences(of: ".", with: ""))
    }
}
