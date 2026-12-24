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
    /// Hora de início (`HH:mm[:ss]`), usada para ordenar os do mesmo dia.
    var time: String?
    /// Último dia, nos eventos de vários dias.
    var endDateText: String?
    var category: String?
    var location: String?
    var imageURL: String?

    enum CodingKeys: String, CodingKey {
        case id, title, category, location, time
        case dateText = "date"
        case endDateText = "end_date"
        case imageURL = "image_url"
    }

    init(id: String, title: String, dateText: String? = nil, category: String? = nil,
         location: String? = nil, imageURL: String? = nil, time: String? = nil, endDateText: String? = nil) {
        self.id = id
        self.title = title
        self.dateText = dateText
        self.category = category
        self.location = location
        self.imageURL = imageURL
        self.time = time
        self.endDateText = endDateText
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.id) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "Evento sem id")
        }
        self.id = id
        title = c.lenientString(.title) ?? ""
        dateText = c.lenientString(.dateText)
        time = c.lenientString(.time)
        endDateText = c.lenientString(.endDateText)
        category = c.lenientString(.category)
        location = c.lenientString(.location)
        imageURL = c.lenientString(.imageURL)
    }

    /// Próximos na ordem da agenda (dia e depois hora), no máximo `limit` (10 no Android).
    static func agenda(_ events: [CityEvent], limit: Int = 10) -> [CityEvent] {
        Array(events.sorted { ($0.dateText ?? "", $0.time ?? "") < ($1.dateText ?? "", $1.time ?? "") }.prefix(limit))
    }

    /// Aquarela padrão de quem não tem foto (port de `bannerPadrao`): o título vale mais que a categoria.
    var bannerAsset: String {
        let title = title.lowercased(), category = (category ?? "").lowercased()
        func has(_ words: String...) -> Bool { words.contains { title.contains($0) } }
        if has("gastr", "culin", "comida", "chef", "degusta", "jantar", "brunch", "sabores", "feijoada", "churrasc") || category.contains("gastr") { return "ev-gastro" }
        if has("feira", "bazar", "brech", "expo", "mercado", "artesan") { return "ev-feira" }
        if has("festival", "reveillon", "réveillon", "virada", "carnaval", "natal", "arraia", "arraiá", "festa") { return "ev-festival" }
        if category == "esportivo" || has("surf", "futev", "campeonato", "corrida", "circuito") { return "ev-esportivo" }
        if category == "cultural" || category == "workshop" { return "ev-cultural" }
        if category == "show" { return "ev-show" }
        return "ev-festival"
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
