import Foundation

// MARK: Serviços

/// Linha de `service_providers`.
struct ServiceProvider: Identifiable, Hashable, Decodable {
    let id: String
    let userID: String
    var name: String
    var description: String
    var priceRange: String?
    var pixKey: String?
    var photoURLs: [String]
    var rating: Double
    var reviewsCount: Int
    /// Vaga de emprego divulgada por um comércio (`kind = 'job'`): sem Pix, sem avaliação e sem atendimento.
    var isJob = false
    var jobType: JobType?

    init(id: String, userID: String, name: String, description: String = "", priceRange: String? = nil, pixKey: String? = nil,
         photoURLs: [String] = [], rating: Double = 0, reviewsCount: Int = 0, isJob: Bool = false, jobType: JobType? = nil) {
        self.isJob = isJob; self.jobType = jobType
        self.id = id; self.userID = userID; self.name = name; self.description = description; self.priceRange = priceRange
        self.pixKey = pixKey; self.photoURLs = photoURLs; self.rating = rating; self.reviewsCount = reviewsCount
    }

    enum CodingKeys: String, CodingKey {
        case id, name, description, rating, kind
        case jobType = "job_type"
        case userID = "user_id", priceRange = "price_range", pixKey = "pix_key", photoURLs = "photo_urls", reviewsCount = "reviews_count"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.id), let owner = c.lenientString(.userID) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "Prestador inválido")
        }
        self.id = id
        userID = owner.lowercased()
        name = c.lenientString(.name) ?? "Prestador"
        description = c.lenientString(.description) ?? ""
        priceRange = c.lenientString(.priceRange)
        pixKey = c.lenientString(.pixKey)
        photoURLs = c.lenientStrings(.photoURLs)
        rating = c.lenientDouble(.rating) ?? 0
        reviewsCount = c.lenientInt(.reviewsCount) ?? 0
        isJob = c.lenientString(.kind) == "job"
        jobType = c.lenientString(.jobType).flatMap(JobType.init)
    }

    var ratingText: String { reviewsCount > 0 ? String(format: "%.1f (%d)", rating, reviewsCount).replacingOccurrences(of: ".", with: ",") : "Novo" }
}

enum JobType: String, CaseIterable, Identifiable {
    case clt, meio_periodo, temporada, diaria, estagio

    var id: String { rawValue }
    var title: String {
        switch self {
        case .clt: "Tempo integral"
        case .meio_periodo: "Meio período"
        case .temporada: "Temporada"
        case .diaria: "Diária"
        case .estagio: "Estágio"
        }
    }

    /// Só comerciante (e admin) divulga vaga; o banco também confere.
    static func canPost(userType: String?) -> Bool {
        ["comerciante", "comerciante_premium", "premium_comercio", "admin"].contains(userType ?? "")
    }
}

/// Avaliação que o usuário já fez de um serviço (uma por pessoa; pode editar).
struct ServiceReview: Identifiable, Equatable, Decodable {
    let id: String
    let providerID: String
    let rating: Int
    let comment: String

    enum CodingKeys: String, CodingKey { case id, rating, comment, providerID = "provider_id" }

    init(id: String, providerID: String, rating: Int, comment: String = "") {
        self.id = id; self.providerID = providerID; self.rating = rating; self.comment = comment
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.id), let provider = c.lenientString(.providerID) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "Avaliação inválida")
        }
        self.id = id; providerID = provider
        rating = c.lenientInt(.rating) ?? 5
        comment = c.lenientString(.comment) ?? ""
    }
}

/// Linha de `service_atendimentos`: cliente e prestador confirmam o serviço; só então o cliente pode avaliar.
struct ServiceAttendance: Equatable, Decodable {
    var clientConfirmed: Bool
    var providerConfirmed: Bool
    var isDone: Bool

    enum CodingKeys: String, CodingKey { case client = "cliente_confirmou_em", provider = "prestador_confirmou_em", done = "concluido_em" }

    init(clientConfirmed: Bool, providerConfirmed: Bool, isDone: Bool = false) {
        self.clientConfirmed = clientConfirmed; self.providerConfirmed = providerConfirmed; self.isDone = isDone
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        clientConfirmed = c.lenientString(.client) != nil
        providerConfirmed = c.lenientString(.provider) != nil
        isDone = c.lenientString(.done) != nil
    }
}

/// Dados do formulário de serviço (criar e editar).
struct ServiceDraft: Equatable {
    var isJob = false
    var jobType: JobType?
    var name = ""
    var description = ""
    var priceRange = ""
    var pixKey = ""

    var isValid: Bool { !name.trimmed.isEmpty && !description.trimmed.isEmpty }
}

// MARK: Caronas

/// Linha de `rides`.
struct Ride: Identifiable, Hashable, Decodable {
    let id: String
    let driverID: String
    var driverName: String
    var origin: String
    var destination: String
    /// `yyyy-MM-dd`
    var date: String
    /// `HH:mm`
    var time: String
    var seats: Int
    var pricePerSeat: Double

    init(id: String, driverID: String, driverName: String = "Motorista", origin: String, destination: String,
         date: String, time: String, seats: Int = 1, pricePerSeat: Double = 0) {
        self.id = id; self.driverID = driverID; self.driverName = driverName; self.origin = origin; self.destination = destination
        self.date = date; self.time = time; self.seats = seats; self.pricePerSeat = pricePerSeat
    }

    enum CodingKeys: String, CodingKey {
        case id, origin, destination, date, time
        case driverID = "driver_id", driverName = "driver_name", seats = "seats_available", pricePerSeat = "price_per_seat"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.id), let driver = c.lenientString(.driverID) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "Carona inválida")
        }
        self.id = id
        driverID = driver.lowercased()
        driverName = c.lenientString(.driverName) ?? "Motorista"
        origin = c.lenientString(.origin) ?? "—"
        destination = c.lenientString(.destination) ?? "—"
        date = String((c.lenientString(.date) ?? "").prefix(10))
        time = String((c.lenientString(.time) ?? "").prefix(5))
        seats = c.lenientInt(.seats) ?? 0
        pricePerSeat = c.lenientDouble(.pricePerSeat) ?? 0
    }

    /// Dia da viagem (meia-noite de Itacaré), se a data for válida.
    var day: Date? { Self.dayFormatter.date(from: date) }

    /// "28/11 às 14:30"
    var whenText: String {
        let parts = date.split(separator: "-")
        let day = parts.count == 3 ? "\(parts[2])/\(parts[1])" : date
        return time.isEmpty ? day : "\(day) às \(time)"
    }

    var priceText: String { pricePerSeat > 0 ? Money.text(pricePerSeat) + " por vaga" : "Grátis" }

    static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TideCalculator.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}

struct RideDraft: Equatable {
    var origin = ""
    var destination = ""
    var day = Date()
    var time = Date()
    var seats = 1
    var price = ""

    var isValid: Bool { !origin.trimmed.isEmpty && !destination.trimmed.isEmpty && seats >= 1 && priceValue != nil }
    /// Vazio = grátis.
    var priceValue: Double? {
        let text = price.trimmed.replacingOccurrences(of: ",", with: ".")
        if text.isEmpty { return 0 }
        guard let value = Double(text), value >= 0 else { return nil }
        return value
    }
}

// MARK: Mercado

/// Linha de `products`.
struct MarketProduct: Identifiable, Hashable, Decodable {
    let id: String
    let sellerID: String
    var sellerName: String
    var title: String
    var description: String
    var price: Double
    var category: String
    var condition: String
    /// `venda` ou `troca`
    var type: String
    var imageURL: String?

    init(id: String, sellerID: String, sellerName: String = "Vendedor", title: String, description: String = "", price: Double = 0,
         category: String = "outro", condition: String = "usado", type: String = "venda", imageURL: String? = nil) {
        self.id = id; self.sellerID = sellerID; self.sellerName = sellerName; self.title = title; self.description = description
        self.price = price; self.category = category; self.condition = condition; self.type = type; self.imageURL = imageURL
    }

    enum CodingKeys: String, CodingKey {
        case id, title, description, price, category, condition, type
        case sellerID = "seller_id", sellerName = "seller_name", imageURL = "image_url"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.id), let seller = c.lenientString(.sellerID) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "Produto inválido")
        }
        self.id = id
        sellerID = seller.lowercased()
        sellerName = c.lenientString(.sellerName) ?? "Vendedor"
        title = c.lenientString(.title) ?? "Sem título"
        description = c.lenientString(.description) ?? ""
        price = c.lenientDouble(.price) ?? 0
        category = c.lenientString(.category) ?? "outro"
        condition = c.lenientString(.condition) ?? "usado"
        type = c.lenientString(.type) ?? "venda"
        imageURL = c.lenientString(.imageURL)
    }

    var isTrade: Bool { type == "troca" }
    var priceText: String { isTrade ? "Troca" : Money.text(price) }
    var conditionText: String { MarketOptions.conditions.first { $0.id == condition }?.title ?? condition.capitalized }
}

enum MarketOptions {
    struct Option: Identifiable, Equatable { let id: String; let title: String }
    static let conditions = [Option(id: "novo", title: "Novo"), Option(id: "seminovo", title: "Seminovo"), Option(id: "usado", title: "Usado")]
    static let types = [Option(id: "venda", title: "Venda"), Option(id: "troca", title: "Troca")]
    static let categories = [
        Option(id: "eletronicos", title: "Eletrônicos"), Option(id: "moda", title: "Moda"), Option(id: "casa", title: "Casa"),
        Option(id: "esporte", title: "Esporte e surf"), Option(id: "veiculos", title: "Veículos"), Option(id: "outro", title: "Outro"),
    ]
}

struct MarketProductDraft: Equatable {
    var title = ""
    var description = ""
    var price = ""
    var category = "outro"
    var condition = "usado"
    var type = "venda"

    var isValid: Bool { !title.trimmed.isEmpty && (type == "troca" || priceValue != nil) }
    var priceValue: Double? {
        let text = price.trimmed.replacingOccurrences(of: ",", with: ".")
        guard let value = Double(text), value >= 0 else { return nil }
        return value
    }
}

// MARK: BnB

/// Linha de `rentals`.
struct Rental: Identifiable, Hashable, Decodable {
    let id: String
    let hostID: String
    var hostName: String
    var title: String
    var description: String
    var propertyType: String
    var bedrooms: Int
    var beds: Int
    var bathrooms: Int
    var maxGuests: Int
    var pricePerNight: Double
    var address: String
    var instagram: String
    var amenities: [String]
    var checkin: String
    var checkout: String
    var rules: String
    var hostBio: String
    var photoURLs: [String]
    var likesCount: Int
    var followersCount: Int

    var coverURL: String? { photoURLs.first }

    init(id: String, hostID: String, hostName: String = "Anfitrião", title: String, description: String = "", propertyType: String = "apartamento",
         bedrooms: Int = 1, beds: Int = 1, bathrooms: Int = 1, maxGuests: Int = 2, pricePerNight: Double = 0, address: String = "",
         instagram: String = "", amenities: [String] = [], checkin: String = "14:00", checkout: String = "11:00", rules: String = "",
         hostBio: String = "", photoURLs: [String] = [], likesCount: Int = 0, followersCount: Int = 0) {
        self.id = id; self.hostID = hostID; self.hostName = hostName; self.title = title; self.description = description
        self.propertyType = propertyType; self.bedrooms = bedrooms; self.beds = beds; self.bathrooms = bathrooms; self.maxGuests = maxGuests
        self.pricePerNight = pricePerNight; self.address = address; self.instagram = instagram; self.amenities = amenities
        self.checkin = checkin; self.checkout = checkout; self.rules = rules; self.hostBio = hostBio; self.photoURLs = photoURLs
        self.likesCount = likesCount; self.followersCount = followersCount
    }

    enum CodingKeys: String, CodingKey {
        case id, title, description, bedrooms, beds, bathrooms, address, instagram, amenities, checkin, checkout, rules
        case hostID = "host_id", hostName = "host_name", propertyType = "property_type", maxGuests = "max_guests"
        case pricePerNight = "price_per_night", hostBio = "host_bio", photoURLs = "photo_urls", imageURL = "image_url"
        case likesCount = "likes_count", followersCount = "followers_count"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.id), let host = c.lenientString(.hostID) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "Hospedagem inválida")
        }
        self.id = id
        hostID = host.lowercased()
        hostName = c.lenientString(.hostName) ?? "Anfitrião"
        title = c.lenientString(.title) ?? "Hospedagem"
        description = c.lenientString(.description) ?? ""
        propertyType = c.lenientString(.propertyType) ?? "apartamento"
        bedrooms = c.lenientInt(.bedrooms) ?? 1
        beds = c.lenientInt(.beds) ?? 1
        bathrooms = c.lenientInt(.bathrooms) ?? 1
        maxGuests = c.lenientInt(.maxGuests) ?? 2
        pricePerNight = c.lenientDouble(.pricePerNight) ?? 0
        address = c.lenientString(.address) ?? ""
        instagram = c.lenientString(.instagram) ?? ""
        amenities = c.lenientStrings(.amenities)
        checkin = c.lenientString(.checkin) ?? "14:00"
        checkout = c.lenientString(.checkout) ?? "11:00"
        rules = c.lenientString(.rules) ?? ""
        hostBio = c.lenientString(.hostBio) ?? ""
        var photos = c.lenientStrings(.photoURLs)
        if photos.isEmpty, let cover = c.lenientString(.imageURL) { photos = [cover] }
        photoURLs = photos
        likesCount = c.lenientInt(.likesCount) ?? 0
        followersCount = c.lenientInt(.followersCount) ?? 0
    }

    var priceText: String { Money.text(pricePerNight) + " / noite" }
    var summaryText: String { "\(maxGuests) hóspedes · \(bedrooms) quarto\(bedrooms == 1 ? "" : "s") · \(beds) cama\(beds == 1 ? "" : "s") · \(bathrooms) banheiro\(bathrooms == 1 ? "" : "s")" }
}

enum RentalOptions {
    static let propertyTypes = [
        MarketOptions.Option(id: "apartamento", title: "Apartamento"), .init(id: "casa", title: "Casa"), .init(id: "pousada", title: "Pousada"),
        .init(id: "chale", title: "Chalé"), .init(id: "quarto", title: "Quarto"), .init(id: "hostel", title: "Hostel"),
    ]
    static let amenities = ["Wi-Fi", "Ar-condicionado", "Cozinha", "Piscina", "Estacionamento", "Café da manhã", "Churrasqueira", "Pet friendly", "Vista para o mar"]
}

struct RentalDraft: Equatable {
    var title = ""
    var description = ""
    var propertyType = "apartamento"
    var bedrooms = 1
    var beds = 1
    var bathrooms = 1
    var maxGuests = 2
    var price = ""
    var address = ""
    var instagram = ""
    var amenities: Set<String> = []
    var checkin = "14:00"
    var checkout = "11:00"
    var rules = ""
    var hostBio = ""

    var isValid: Bool { !title.trimmed.isEmpty && priceValue != nil }
    var priceValue: Double? {
        let text = price.trimmed.replacingOccurrences(of: ",", with: ".")
        guard let value = Double(text), value > 0 else { return nil }
        return value
    }

    init() {}

    init(_ rental: Rental) {
        title = rental.title; description = rental.description; propertyType = rental.propertyType; bedrooms = rental.bedrooms
        beds = rental.beds; bathrooms = rental.bathrooms; maxGuests = rental.maxGuests
        price = rental.pricePerNight == rental.pricePerNight.rounded() ? String(Int(rental.pricePerNight)) : String(rental.pricePerNight)
        address = rental.address; instagram = rental.instagram; amenities = Set(rental.amenities); checkin = rental.checkin
        checkout = rental.checkout; rules = rental.rules; hostBio = rental.hostBio
    }
}

// MARK: Chat dos anúncios

/// Mensagem de `service_messages`, `rides_messages`, `marketplace_messages` ou `rental_messages`.
struct ThreadMessage: Identifiable, Equatable, Decodable {
    let id: String
    let senderID: String
    var receiverID: String?
    var content: String
    var imageURL: String?
    var createdAt: Date?
    var authorName: String?

    init(id: String, senderID: String, receiverID: String? = nil, content: String, imageURL: String? = nil,
         createdAt: Date? = nil, authorName: String? = nil) {
        self.id = id; self.senderID = senderID.lowercased(); self.receiverID = receiverID?.lowercased(); self.content = content
        self.imageURL = imageURL; self.createdAt = createdAt; self.authorName = authorName
    }

    enum CodingKeys: String, CodingKey {
        case id, content
        case senderID = "sender_id", receiverID = "receiver_id", imageURL = "image_url", createdAt = "created_at"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.id), let sender = c.lenientString(.senderID) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "Mensagem inválida")
        }
        self.id = id
        senderID = sender.lowercased()
        receiverID = c.lenientString(.receiverID)?.lowercased()
        content = c.lenientString(.content) ?? ""
        imageURL = c.lenientString(.imageURL)
        createdAt = DateParsing.parse(c.lenientString(.createdAt))
    }
}

// MARK: Salve! / SOS

/// Contato da rede S.O.S (linha de `friends` + perfil do amigo).
struct SOSContact: Identifiable, Equatable {
    enum Status: String { case none, pending, accepted }

    let relationID: String
    let contactID: String
    var name: String
    var avatarURL: String?
    var status: Status
    /// Quem enviou o convite (quando `pending`).
    var senderID: String?

    var id: String { relationID }
    func isIncomingInvite(me: String) -> Bool { status == .pending && senderID?.lowercased() != me.lowercased() }
    func isOutgoingInvite(me: String) -> Bool { status == .pending && senderID?.lowercased() == me.lowercased() }
}

enum AlertUrgency: String { case low, medium, high, critical

    var title: String {
        switch self {
        case .low: "Baixa"
        case .medium: "Média"
        case .high: "Alta"
        case .critical: "Crítica"
        }
    }
}

/// Linha de `alerts`.
struct SafetyAlert: Identifiable, Equatable, Decodable {
    let id: String
    let userID: String
    var userName: String
    var title: String
    var description: String
    var type: String
    var urgency: AlertUrgency
    var isSOS: Bool
    var latitude: Double?
    var longitude: Double?
    var createdAt: Date?
    var notifiedUserIDs: [String]

    init(id: String, userID: String, userName: String = "Usuário", title: String, description: String = "", type: String = "other",
         urgency: AlertUrgency = .medium, isSOS: Bool = false, latitude: Double? = nil, longitude: Double? = nil,
         createdAt: Date? = nil, notifiedUserIDs: [String] = []) {
        self.id = id; self.userID = userID.lowercased(); self.userName = userName; self.title = title; self.description = description
        self.type = type; self.urgency = urgency; self.isSOS = isSOS; self.latitude = latitude; self.longitude = longitude
        self.createdAt = createdAt; self.notifiedUserIDs = notifiedUserIDs.map { $0.lowercased() }
    }

    enum CodingKeys: String, CodingKey {
        case id, title, description, type, latitude, longitude
        case userID = "user_id", userName = "user_name", urgency = "urgency_level", isSOS = "is_sos"
        case createdAt = "created_date", notified = "notified_users"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.id), let owner = c.lenientString(.userID) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "Alerta inválido")
        }
        self.id = id
        userID = owner.lowercased()
        userName = c.lenientString(.userName) ?? "Usuário"
        title = c.lenientString(.title) ?? "Alerta"
        description = c.lenientString(.description) ?? ""
        type = c.lenientString(.type) ?? "other"
        urgency = AlertUrgency(rawValue: c.lenientString(.urgency) ?? "") ?? .medium
        isSOS = c.lenientBool(.isSOS) ?? false
        latitude = c.lenientDouble(.latitude)
        longitude = c.lenientDouble(.longitude)
        createdAt = DateParsing.parse(c.lenientString(.createdAt))
        notifiedUserIDs = c.lenientStrings(.notified).map { $0.lowercased() }
    }

    /// Eu vejo o alerta se é meu ou se fui avisado por ele.
    func isVisible(to userID: String) -> Bool {
        let me = userID.lowercased()
        return self.userID == me || notifiedUserIDs.contains(me)
    }
}

/// Gravidade escolhida na Central de Ajuda (mesmas três do web).
enum SOSLevel: String, CaseIterable, Identifiable {
    case critical, danger, help

    var id: String { rawValue }

    var title: String {
        switch self {
        case .critical: "S.O.S crítico"
        case .danger: "Perigo ou suspeito"
        case .help: "Preciso de ajuda"
        }
    }

    var subtitle: String {
        switch self {
        case .critical: "Perigo imediato. Segure por 6 segundos: avisa toda a sua rede com a sua localização."
        case .danger: "Algo suspeito ou perigoso por perto. Descreva e escolha quem avisar."
        case .help: "Carro atolado, pneu furado, preciso de uma mão. Descreva e escolha quem avisar."
        }
    }

    // Valores gravados em `alerts`, iguais aos do CreateAlertModal.jsx.
    var alertTitle: String {
        switch self {
        case .critical: "S.O.S CRÍTICO"
        case .danger: "Perigo / Suspeito"
        case .help: "Preciso de Ajuda"
        }
    }

    var alertType: String {
        switch self {
        case .critical: "personal"
        case .danger: "other"
        case .help: "stuck_car"
        }
    }

    var urgency: AlertUrgency {
        switch self {
        case .critical: .critical
        case .danger: .high
        case .help: .medium
        }
    }

    var isSOS: Bool { self != .help }
}

// MARK: Utilidades

enum Money {
    static func text(_ value: Double) -> String {
        formatter.string(from: NSNumber(value: value)) ?? String(format: "R$ %.2f", value)
    }

    private static let formatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = Locale(identifier: "pt_BR")
        return formatter
    }()
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
