import Foundation

/// Linha de `clubs`. Dois tipos: abertos (`is_paid = false`) e pagos.
struct Club: Identifiable, Hashable, Decodable {
    let id: String
    var name: String
    var description: String?
    var category: String
    var imageURL: String?
    var isPaid: Bool
    var price: Double
    var memberLimit: Int?

    init(id: String, name: String, description: String? = nil, category: String = "Geral", imageURL: String? = nil,
         isPaid: Bool = false, price: Double = 0, memberLimit: Int? = nil) {
        self.id = id; self.name = name; self.description = description; self.category = category
        self.imageURL = imageURL; self.isPaid = isPaid; self.price = price; self.memberLimit = memberLimit
    }

    enum CodingKeys: String, CodingKey {
        case id, name, description, category, price
        case imageURL = "image_url", isPaid = "is_paid", memberLimit = "member_limit"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.id) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "Clube sem id")
        }
        self.id = id
        name = c.lenientString(.name) ?? "Clube"
        description = c.lenientString(.description)
        category = c.lenientString(.category) ?? "Geral"
        imageURL = c.lenientString(.imageURL)
        isPaid = c.lenientBool(.isPaid) ?? false
        price = Double(c.lenientString(.price) ?? "") ?? 0
        memberLimit = c.lenientInt(.memberLimit)
    }

    /// "R$ 29,90" (pt-BR) ou "Gratuito".
    var priceText: String {
        guard isPaid else { return "Gratuito" }
        return Self.currency.string(from: NSNumber(value: price)) ?? String(format: "R$ %.2f", price)
    }

    var limitText: String { memberLimit.map { "\($0) membros" } ?? "Ilimitadas" }

    private static let currency: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = Locale(identifier: "pt_BR")
        return formatter
    }()
}

struct ClubMessage: Identifiable, Equatable, Decodable {
    let id: String
    let userID: String
    var content: String
    var createdAt: Date?
    var authorName: String?

    init(id: String, userID: String, content: String, createdAt: Date? = nil, authorName: String? = nil) {
        self.id = id; self.userID = userID; self.content = content; self.createdAt = createdAt; self.authorName = authorName
    }

    enum CodingKeys: String, CodingKey {
        case id, content, profiles
        case userID = "user_id", createdAt = "created_at"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.id), let user = c.lenientString(.userID) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "Mensagem inválida")
        }
        self.id = id
        userID = user.lowercased()
        content = c.lenientString(.content) ?? ""
        createdAt = DateParsing.parse(c.lenientString(.createdAt))
        authorName = c.embeddedProfile(.profiles)?.fullName
    }
}

struct ClubMember: Identifiable, Equatable, Decodable {
    let userID: String
    var name: String?
    var avatarURL: String?
    var joinedAt: Date?

    var id: String { userID }

    init(userID: String, name: String? = nil, avatarURL: String? = nil, joinedAt: Date? = nil) {
        self.userID = userID; self.name = name; self.avatarURL = avatarURL; self.joinedAt = joinedAt
    }

    enum CodingKeys: String, CodingKey {
        case profiles
        case userID = "user_id", joinedAt = "created_at"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let user = c.lenientString(.userID) else {
            throw DecodingError.dataCorruptedError(forKey: .userID, in: c, debugDescription: "Membro sem user_id")
        }
        userID = user.lowercased()
        joinedAt = DateParsing.parse(c.lenientString(.joinedAt))
        let profile = c.embeddedProfile(.profiles)
        name = profile?.fullName
        avatarURL = profile?.avatarURL
    }
}

struct ClubPhoto: Identifiable, Equatable, Decodable {
    let id: String
    let userID: String
    let imageURL: String
    var createdAt: Date?
    var authorName: String?

    init(id: String, userID: String, imageURL: String, createdAt: Date? = nil, authorName: String? = nil) {
        self.id = id; self.userID = userID; self.imageURL = imageURL; self.createdAt = createdAt; self.authorName = authorName
    }

    enum CodingKeys: String, CodingKey {
        case id, profiles
        case userID = "user_id", imageURL = "image_url", createdAt = "created_at"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.id), let user = c.lenientString(.userID), let url = c.lenientString(.imageURL) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "Foto inválida")
        }
        self.id = id
        userID = user.lowercased()
        imageURL = url
        createdAt = DateParsing.parse(c.lenientString(.createdAt))
        authorName = c.embeddedProfile(.profiles)?.fullName
    }
}

/// O que pode ser denunciado (Guideline 1.2 da App Store: conteúdo gerado por usuários).
enum ReportTarget: Equatable {
    case clubMessage(id: String, authorID: String, clubID: String)
    case clubPhoto(id: String, authorID: String, clubID: String)
    case user(id: String)
    /// Anúncio de Serviços, Caronas, Mercado ou BnB.
    case listing(ListingKind, id: String, ownerID: String)
    /// Mensagem de chat de um anúncio.
    case threadMessage(ListingKind, id: String, authorID: String)
    /// Alerta da Central de Ajuda (Salve!).
    case alert(id: String, ownerID: String)

    var type: String {
        switch self {
        case .clubMessage: "club_message"
        case .clubPhoto: "club_photo"
        case .user: "user"
        case let .listing(kind, _, _): kind.rawValue
        case let .threadMessage(kind, _, _): "\(kind.rawValue)_message"
        case .alert: "alert"
        }
    }

    var contentID: String {
        switch self {
        case let .clubMessage(id, _, _), let .clubPhoto(id, _, _): id
        case let .user(id): id
        case let .listing(_, id, _), let .threadMessage(_, id, _): id
        case let .alert(id, _): id
        }
    }

    var reportedUserID: String {
        switch self {
        case let .clubMessage(_, author, _), let .clubPhoto(_, author, _): author
        case let .user(id): id
        case let .listing(_, _, owner): owner
        case let .threadMessage(_, _, author): author
        case let .alert(_, owner): owner
        }
    }

    var clubID: String? {
        switch self {
        case let .clubMessage(_, _, club), let .clubPhoto(_, _, club): club
        case .user, .listing, .threadMessage, .alert: nil
        }
    }
}

/// Tipos de anúncio com chat próprio (cada um tem sua tabela de mensagens).
enum ListingKind: String, CaseIterable {
    case service, ride, product, rental, delivery

    var messagesTable: String {
        switch self {
        case .service: "service_messages"
        case .ride: "rides_messages"
        case .product: "marketplace_messages"
        case .rental: "rental_messages"
        case .delivery: "delivery_messages"
        }
    }

    var threadColumn: String {
        switch self {
        case .service: "provider_id"
        case .ride: "ride_id"
        case .product: "product_id"
        case .rental: "rental_id"
        case .delivery: "delivery_id"
        }
    }

    /// `delivery_messages` não tem `receiver_id`: o RLS limita a conversa às duas partes da entrega.
    var hasReceiver: Bool { self != .delivery }

    /// Só `service_messages` tem a coluna `image_url`.
    var supportsImages: Bool { self == .service }
}

/// Motivos aceitos por `reportar_conteudo` (iguais aos do Android).
enum ReportReason: String, CaseIterable, Identifiable {
    case spam = "Spam ou propaganda"
    case offensive = "Ofensivo ou discriminatório"
    case harassment = "Assédio ou ameaça"
    case sexual = "Conteúdo sexual ou nudez"
    case fraud = "Golpe ou fraude"
    case falseInfo = "Informação falsa"
    case danger = "Perigo ou risco à segurança"
    case other = "Outro motivo"

    var id: String { rawValue }

    /// Código gravado em `content_reports.reason`.
    var code: String {
        switch self {
        case .spam: "spam"
        case .offensive: "ofensivo"
        case .harassment: "assedio"
        case .sexual: "sexual"
        case .fraud: "golpe"
        case .falseInfo: "falso"
        case .danger: "perigo"
        case .other: "outro"
        }
    }

    static func title(forCode code: String) -> String { allCases.first { $0.code == code }?.rawValue ?? code }
}

struct XPAward: Decodable, Equatable {
    let awarded: Bool
    let amount: Int

    init(awarded: Bool, amount: Int = 0) { self.awarded = awarded; self.amount = amount }

    enum CodingKeys: String, CodingKey { case awarded, amount }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        awarded = c.lenientBool(.awarded) ?? false
        amount = c.lenientInt(.amount) ?? 0
    }
}
