import Foundation

struct AdminReport: Identifiable, Equatable, Decodable {
    let id: String
    let createdAt: Date?
    let contentType: String
    let contentID: String
    let reason: String
    let status: String
    let details: String?
    let reportedID: String?
    let reporterID: String?
    var reportedName: String?
    var reporterName: String?

    enum CodingKeys: String, CodingKey {
        case id, reason, status
        case details
        case createdAt = "created_at", contentType = "target_type", contentID = "target_id"
        case reportedID = "target_user_id", reporterID = "reporter_id"
    }

    init(id: String, createdAt: Date? = nil, contentType: String, contentID: String = "", reason: String, status: String = "open",
         details: String? = nil, reportedID: String? = nil, reporterID: String? = nil, reportedName: String? = nil, reporterName: String? = nil) {
        self.details = details; self.reportedID = reportedID; self.reporterID = reporterID
        self.id = id; self.createdAt = createdAt; self.contentType = contentType; self.contentID = contentID
        self.reason = reason; self.status = status; self.reportedName = reportedName; self.reporterName = reporterName
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.id) else { throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "sem id") }
        self.id = id
        createdAt = c.lenientString(.createdAt).flatMap(AdminReport.parseDate)
        contentType = c.lenientString(.contentType) ?? "?"
        contentID = c.lenientString(.contentID) ?? ""
        reason = c.lenientString(.reason) ?? ""
        status = c.lenientString(.status) ?? "open"
        details = c.lenientString(.details)
        reportedID = c.lenientString(.reportedID)?.lowercased()
        reporterID = c.lenientString(.reporterID)?.lowercased()
    }

    static func parseDate(_ text: String) -> Date? {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = withFraction.date(from: text) { return d }
        return ISO8601DateFormatter().date(from: text)
    }

    var isOpen: Bool { status == "open" }
    var reasonTitle: String { ReportReason.title(forCode: reason) }

    /// Nome em português do tipo de conteúdo denunciado.
    var typeTitle: String { AdminReport.typeNames[contentType] ?? contentType }

    /// Denúncia de usuário não tem conteúdo para remover.
    var canRemoveContent: Bool { !contentID.isEmpty && Self.removable.contains(contentType) }

    /// Tipos que a RPC `admin_remove_reported_content` sabe apagar.
    static let removable: Set<String> = ["club_message", "club_photo", "service", "servico", "vaga", "ride", "carona", "product", "anuncio",
                                         "rental", "aluguel", "alert", "alerta", "sos", "service_message", "ride_message", "product_message",
                                         "rental_message", "delivery", "delivery_message", "post"]

    static let typeNames: [String: String] = [
        "club_message": "Mensagem de clube", "club_photo": "Foto de clube", "user": "Usuário",
        "service": "Serviço", "ride": "Carona", "product": "Produto", "rental": "Hospedagem", "alert": "Alerta",
        "service_message": "Mensagem (serviço)", "ride_message": "Mensagem (carona)",
        "product_message": "Mensagem (mercado)", "rental_message": "Mensagem (BnB)",
        "delivery": "Entrega", "delivery_message": "Mensagem (entrega)",
        // Nomes usados pelo Android.
        "servico": "Serviço", "vaga": "Vaga", "carona": "Carona", "anuncio": "Produto", "aluguel": "Hospedagem", "alerta": "Alerta", "sos": "S.O.S",
        "post": "Publicação", "comentario": "Comentário", "mensagem": "Mensagem", "chat": "Conversa", "perfil": "Usuário",
        "passeio_foto": "Foto de passeio", "achado": "Achados e Perdidos",
    ]
}

struct AdminMetrics: Equatable, Decodable {
    var users: Int?
    var merchants: Int?
    var checkins30d: Int?
    var upcomingEvents: Int?
    var openReports: Int?
}

struct EventDraft: Equatable {
    var title = ""
    var description = ""
    var dateText = ""
    var time = ""
    var location = ""
    var category = "outro"
    var isFree = true
    var priceText = ""
    var rewardXP = 50
    var imageURL = ""

    static let categories = ["show", "festival", "feira", "cultural", "esportivo", "gastronico", "workshop", "outro"]

    init() {}

    init(_ event: AppEvent) {
        title = event.title; description = event.description ?? ""; dateText = event.dateText; time = event.time ?? ""
        location = event.location ?? ""; category = event.category; isFree = event.isFree
        priceText = event.price.map { String($0) } ?? ""; rewardXP = event.rewardXP; imageURL = event.imageURL?.absoluteString ?? ""
    }

    var price: Double { isFree ? 0 : (Double(priceText.replacingOccurrences(of: ",", with: ".")) ?? 0) }

    /// Mensagem de erro do formulário, ou `nil` se estiver válido.
    var validationError: String? {
        if title.trimmingCharacters(in: .whitespaces).count < 3 { return "Informe o título do evento." }
        if EventCalendar.date(from: dateText) == nil { return "Data inválida (use AAAA-MM-DD)." }
        if !isFree && price <= 0 { return "Informe o valor do ingresso." }
        if !imageURL.isEmpty, URL(string: imageURL)?.scheme?.hasPrefix("http") != true { return "O link da imagem precisa começar com http." }
        if !(0...1000).contains(rewardXP) { return "XP de 0 a 1000." }
        return nil
    }
}

struct AtitudeDraft: Equatable {
    var title = ""
    var description = ""
    var status = ""
    var bannerURL = ""
    var details = ""
    var prize = ""
    var category = ""
    var endDateText = ""

    init(kind: AtitudeKind) { status = kind.defaultStatus; if kind == .projetos { category = "Meio Ambiente" } }

    init(_ item: AtitudeItem) {
        title = item.title; description = item.description ?? ""; status = item.status ?? ""
        bannerURL = item.bannerURL?.absoluteString ?? ""; details = item.details ?? ""; prize = item.prize ?? ""
        category = item.category ?? ""; endDateText = String((item.endDateText ?? "").prefix(10))
    }

    static func statuses(for kind: AtitudeKind) -> [String] {
        switch kind {
        case .ligas: ["Inscrições Abertas", "Em Andamento", "Encerrada"]
        case .votacoes: ["Aberta", "Encerrada"]
        case .vaquinhas: ["Arrecadando", "Encerrada"]
        case .projetos, .campanhas: ["Ativo", "Encerrado"]
        }
    }

    func validationError(kind: AtitudeKind) -> String? {
        if title.trimmingCharacters(in: .whitespaces).count < 3 { return "Informe o título." }
        if !bannerURL.isEmpty, URL(string: bannerURL)?.scheme?.hasPrefix("http") != true { return "O link do banner precisa começar com http." }
        if kind == .votacoes, !endDateText.isEmpty, EventCalendar.date(from: endDateText) == nil { return "Data de encerramento inválida (AAAA-MM-DD)." }
        return nil
    }
}

struct LeagueRequest: Identifiable, Equatable {
    let id: String
    let name: String
    let chessUsername: String?
}
