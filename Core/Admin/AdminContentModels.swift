import Foundation

/// QR Codes que o admin imprime para os locais e eventos (mesmos formatos aceitos pelos leitores do app e do web).
enum AdminQR {
    /// Tipos de QR do local que levam um código secreto, gerado pelo banco. Gerar outro invalida o impresso.
    enum Kind: String, CaseIterable, Identifiable {
        case checkIn = "Check-in", loyalty = "Fidelidade"
        var id: String { rawValue }
        var path: String { self == .checkIn ? "checkin" : "fiel" }
        var rpc: String { self == .checkIn ? "qr_checkin_local" : "fidelidade_qr_local" }
    }

    static func url(_ kind: Kind, merchantID: String, token: String) -> String {
        "\(AppConfig.webBaseURL.absoluteString)/\(kind.path)/\(merchantID)?t=\(token)"
    }

    /// A placa do evento leva só o id: é o que o leitor do Android aceita.
    static func eventCode(eventID: String) -> String { eventID }
}

/// Linha de `merchants` para edição (campos extras além dos do mapa).
struct AdminPlace: Identifiable, Hashable, Decodable {
    let id: String
    var name: String
    var category: String
    var description: String?
    var address: String?
    var latitude: Double?
    var longitude: Double?
    var hasDelivery: Bool
    var isPartner: Bool
    var imageURL: String?
    var reservationURL: String?
    var menuURL: String?
    var shopURL: String?
    var serviceURL: String?

    enum CodingKeys: String, CodingKey {
        case id, name, category, description, address, latitude, longitude
        case hasDelivery = "has_delivery", isPartner = "is_partner", imageURL = "image_url"
        case reservationURL = "reservation_url", menuURL = "menu_url", shopURL = "shop_url", serviceURL = "service_url"
    }

    init(id: String, name: String, category: String = "", description: String? = nil, address: String? = nil, latitude: Double? = nil,
         longitude: Double? = nil, hasDelivery: Bool = false, isPartner: Bool = false, imageURL: String? = nil) {
        self.id = id; self.name = name; self.category = category; self.description = description; self.address = address
        self.latitude = latitude; self.longitude = longitude; self.hasDelivery = hasDelivery; self.isPartner = isPartner
        self.imageURL = imageURL
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.id), let name = c.lenientString(.name) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "local incompleto")
        }
        self.id = id; self.name = name
        category = c.lenientString(.category) ?? ""
        description = c.lenientString(.description)
        address = c.lenientString(.address)
        latitude = c.lenientDouble(.latitude)
        longitude = c.lenientDouble(.longitude)
        hasDelivery = c.lenientBool(.hasDelivery) ?? false
        isPartner = c.lenientBool(.isPartner) ?? false
        imageURL = c.lenientString(.imageURL)
        reservationURL = c.lenientString(.reservationURL)
        menuURL = c.lenientString(.menuURL)
        shopURL = c.lenientString(.shopURL)
        serviceURL = c.lenientString(.serviceURL)
    }
}

struct PlaceDraft: Equatable {
    var name = ""
    var category = ""
    var description = ""
    var address = ""
    var latitudeText = ""
    var longitudeText = ""
    var hasDelivery = false
    var isPartner = false
    var imageURL = ""
    var reservationURL = ""
    var menuURL = ""
    var shopURL = ""
    var serviceURL = ""

    init() {}

    init(_ p: AdminPlace) {
        name = p.name; category = p.category; description = p.description ?? ""; address = p.address ?? ""
        latitudeText = p.latitude.map { String($0) } ?? ""; longitudeText = p.longitude.map { String($0) } ?? ""
        hasDelivery = p.hasDelivery; isPartner = p.isPartner; imageURL = p.imageURL ?? ""
        reservationURL = p.reservationURL ?? ""; menuURL = p.menuURL ?? ""; shopURL = p.shopURL ?? ""; serviceURL = p.serviceURL ?? ""
    }

    private static func number(_ text: String) -> Double? { Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")) }
    var latitude: Double? { Self.number(latitudeText) }
    var longitude: Double? { Self.number(longitudeText) }

    private static func isHTTP(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespaces)
        return t.isEmpty || (URL(string: t)?.scheme?.lowercased()).map { $0 == "http" || $0 == "https" } == true
    }

    var validationError: String? {
        if name.trimmingCharacters(in: .whitespaces).count < 2 { return "Informe o nome do local." }
        if category.trimmingCharacters(in: .whitespaces).isEmpty { return "Informe a categoria." }
        let hasLat = !latitudeText.trimmingCharacters(in: .whitespaces).isEmpty
        let hasLng = !longitudeText.trimmingCharacters(in: .whitespaces).isEmpty
        if hasLat != hasLng { return "Informe latitude e longitude juntas." }
        if hasLat {
            guard let lat = latitude, let lng = longitude, (-90...90).contains(lat), (-180...180).contains(lng) else {
                return "Coordenadas inválidas."
            }
        }
        for (label, value) in [("imagem", imageURL), ("reserva", reservationURL), ("cardápio", menuURL), ("loja", shopURL), ("serviço", serviceURL)] where !Self.isHTTP(value) {
            return "O link de \(label) precisa começar com http."
        }
        return nil
    }
}

struct AdminClaim: Identifiable, Equatable, Decodable {
    let id: String
    let userID: String?
    let notes: String?
    let createdAt: Date?
    let merchantName: String
    let category: String?

    private struct Merchant: Decodable { let name: String?; let category: String? }

    enum CodingKeys: String, CodingKey { case id, notes, merchants, userID = "user_id", createdAt = "created_at" }

    init(id: String, userID: String? = nil, notes: String? = nil, createdAt: Date? = nil, merchantName: String, category: String? = nil) {
        self.id = id; self.userID = userID; self.notes = notes; self.createdAt = createdAt; self.merchantName = merchantName; self.category = category
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.id) else { throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "sem id") }
        self.id = id
        userID = c.lenientString(.userID)
        notes = c.lenientString(.notes)
        createdAt = c.lenientString(.createdAt).flatMap(AdminReport.parseDate)
        let m = try? c.decodeIfPresent(Merchant.self, forKey: .merchants)
        merchantName = m?.name ?? "Local"
        category = m?.category
    }
}

struct AdminPromotion: Identifiable, Equatable, Decodable {
    let id: String
    var title: String
    var description: String
    var status: String
    var clicks: Int

    enum CodingKeys: String, CodingKey { case id, title, description, status, clicks = "clicks_count" }

    init(id: String, title: String, description: String = "", status: String = "active", clicks: Int = 0) {
        self.id = id; self.title = title; self.description = description; self.status = status; self.clicks = clicks
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.id) else { throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "sem id") }
        self.id = id
        title = c.lenientString(.title) ?? "Sem título"
        description = c.lenientString(.description) ?? ""
        status = c.lenientString(.status) ?? "active"
        clicks = c.lenientInt(.clicks) ?? 0
    }

    static let statuses = ["active", "paused", "ended"]
    static func statusTitle(_ status: String) -> String {
        switch status { case "active": "Ativa"; case "paused": "Pausada"; case "ended": "Encerrada"; default: status }
    }

    var validationError: String? { title.trimmingCharacters(in: .whitespaces).count < 3 ? "Informe o título." : nil }
}

struct ClubDraft: Equatable {
    var name = ""
    var description = ""
    var category = "Geral"
    var imageURL = ""
    var isPaid = false
    var priceText = ""
    var limitText = ""

    init() {}

    init(_ club: Club) {
        name = club.name; description = club.description ?? ""; category = club.category; imageURL = club.imageURL ?? ""
        isPaid = club.isPaid; priceText = club.isPaid ? String(club.price) : ""; limitText = club.memberLimit.map(String.init) ?? ""
    }

    var price: Double { isPaid ? (Double(priceText.replacingOccurrences(of: ",", with: ".")) ?? 0) : 0 }
    var memberLimit: Int? { Int(limitText.trimmingCharacters(in: .whitespaces)) }

    var validationError: String? {
        if name.trimmingCharacters(in: .whitespaces).count < 3 { return "Informe o nome do clube." }
        if isPaid && price <= 0 { return "Informe o valor do clube pago." }
        if !limitText.trimmingCharacters(in: .whitespaces).isEmpty, (memberLimit ?? 0) < 1 { return "O limite de membros precisa ser um número maior que zero." }
        if !imageURL.isEmpty, URL(string: imageURL)?.scheme?.hasPrefix("http") != true { return "O link da imagem precisa começar com http." }
        return nil
    }
}
