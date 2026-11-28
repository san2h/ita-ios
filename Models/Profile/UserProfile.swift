import Foundation

/// Linha completa de `profiles` usada no Painel (Perfil). Decodificação tolerante: o schema não é versionado no web.
struct UserProfile: Decodable, Equatable {
    var id: String
    var fullName: String?
    var avatarURL: String?
    var bio: String?
    var instagram: String?
    var facebook: String?
    var xLink: String?
    var threads: String?
    var linkedin: String?
    var chessUsername: String?
    var itacoins: Int
    var xp: Int
    var isVerified: Bool
    var verificationRequested: Bool
    var userType: String?
    var inviteCode: String?

    init(id: String, fullName: String? = nil, avatarURL: String? = nil, bio: String? = nil,
         instagram: String? = nil, facebook: String? = nil, xLink: String? = nil, threads: String? = nil,
         linkedin: String? = nil, chessUsername: String? = nil, itacoins: Int = 0, xp: Int = 0,
         isVerified: Bool = false, verificationRequested: Bool = false, userType: String? = nil,
         inviteCode: String? = nil) {
        self.id = id; self.fullName = fullName; self.avatarURL = avatarURL; self.bio = bio
        self.instagram = instagram; self.facebook = facebook; self.xLink = xLink; self.threads = threads
        self.linkedin = linkedin; self.chessUsername = chessUsername; self.itacoins = itacoins; self.xp = xp
        self.isVerified = isVerified; self.verificationRequested = verificationRequested
        self.userType = userType; self.inviteCode = inviteCode
    }

    enum CodingKeys: String, CodingKey {
        case id, bio, instagram, facebook, threads, linkedin, itacoins, xp
        case fullName = "full_name", avatarURL = "avatar_url", xLink = "x_link", chessUsername = "chess_username"
        case isVerified = "is_verified", verificationRequested = "verification_requested"
        case userType = "user_type", inviteCode = "invite_code"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.lenientString(.id) ?? ""
        fullName = c.lenientString(.fullName)
        avatarURL = c.lenientString(.avatarURL)
        bio = c.lenientString(.bio)
        instagram = c.lenientString(.instagram)
        facebook = c.lenientString(.facebook)
        xLink = c.lenientString(.xLink)
        threads = c.lenientString(.threads)
        linkedin = c.lenientString(.linkedin)
        chessUsername = c.lenientString(.chessUsername)
        itacoins = Self.wholeNumber(c.lenientString(.itacoins))
        xp = Self.wholeNumber(c.lenientString(.xp))
        isVerified = c.lenientBool(.isVerified) ?? false
        verificationRequested = c.lenientBool(.verificationRequested) ?? false
        userType = c.lenientString(.userType)
        inviteCode = c.lenientString(.inviteCode)
    }

    /// `xp` e `itacoins` podem vir como inteiro, decimal ou texto.
    static func wholeNumber(_ text: String?) -> Int {
        guard let text, let value = Double(text) else { return 0 }
        return Int(value.rounded())
    }
}

/// Campos editáveis do perfil (mesmos do `handleSaveProfile` do web).
struct ProfileEdits: Encodable, Equatable {
    var fullName: String
    var bio: String
    var instagram: String
    var facebook: String
    var xLink: String
    var threads: String
    var linkedin: String
    var chessUsername: String

    enum CodingKeys: String, CodingKey {
        case bio, instagram, facebook, threads, linkedin
        case fullName = "full_name", xLink = "x_link", chessUsername = "chess_username"
    }

    init(profile: UserProfile?, fallbackName: String) {
        fullName = profile?.fullName ?? fallbackName
        bio = profile?.bio ?? ""
        instagram = profile?.instagram ?? ""
        facebook = profile?.facebook ?? ""
        xLink = profile?.xLink ?? ""
        threads = profile?.threads ?? ""
        linkedin = profile?.linkedin ?? ""
        chessUsername = profile?.chessUsername ?? ""
    }

    /// Mesma validação do web: nickname obrigatório.
    var isValid: Bool { !fullName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var trimmed: ProfileEdits {
        var copy = self
        copy.fullName = fullName.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.bio = bio.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.instagram = instagram.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.facebook = facebook.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.xLink = xLink.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.threads = threads.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.linkedin = linkedin.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.chessUsername = chessUsername.trimmingCharacters(in: .whitespacesAndNewlines)
        return copy
    }
}

/// Níveis de XP (cópia de `LEVEL_THRESHOLDS` do Dashboard.jsx).
struct XPLevel: Equatable, Identifiable {
    let name: String
    let emoji: String
    let min: Int
    let max: Int
    let colorHex: UInt32

    var id: String { name }

    static let all: [XPLevel] = [
        XPLevel(name: "Visitante", emoji: "👋", min: 0, max: 100, colorHex: 0x38BDF8),
        XPLevel(name: "Explorador", emoji: "🧭", min: 100, max: 300, colorHex: 0x34D399),
        XPLevel(name: "Itacarézin", emoji: "🌊", min: 300, max: 700, colorHex: 0x0EA5E9),
        XPLevel(name: "Itacaré", emoji: "☀️", min: 700, max: 1500, colorHex: 0xEAB308),
        XPLevel(name: "Itacarézeiro", emoji: "🏆", min: 1500, max: 99_999, colorHex: 0xA855F7),
    ]

    static func level(for xp: Int) -> XPLevel {
        all.first { xp >= $0.min && xp < $0.max } ?? (xp >= 99_999 ? all[all.count - 1] : all[0])
    }

    static func next(after xp: Int) -> XPLevel? {
        guard let index = all.firstIndex(where: { xp >= $0.min && xp < $0.max }) else { return nil }
        return index + 1 < all.count ? all[index + 1] : nil
    }

    /// 0...1 até o próximo nível (1 no nível máximo).
    static func progress(for xp: Int) -> Double {
        let current = level(for: xp)
        guard let next = next(after: xp) else { return 1 }
        let span = Double(next.min - current.min)
        return span > 0 ? Swift.min(Swift.max(Double(xp - current.min) / span, 0), 1) : 1
    }
}

/// Linha de `itacoin_transactions`.
struct ItacoinTransaction: Decodable, Identifiable, Equatable {
    let id: String
    let amount: Int
    let type: String?
    let description: String?
    let createdAt: Date?

    init(id: String, amount: Int, type: String? = nil, description: String? = nil, createdAt: Date? = nil) {
        self.id = id; self.amount = amount; self.type = type; self.description = description; self.createdAt = createdAt
    }

    enum CodingKeys: String, CodingKey {
        case id, amount, type, description
        case createdAt = "created_at"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.id) else {
            throw DecodingError.keyNotFound(CodingKeys.id, .init(codingPath: decoder.codingPath, debugDescription: "id ausente"))
        }
        self.id = id
        amount = UserProfile.wholeNumber(c.lenientString(.amount))
        type = c.lenientString(.type)
        description = c.lenientString(.description)
        createdAt = DateParsing.parse(c.lenientString(.createdAt))
    }

    var isCredit: Bool { amount >= 0 }
}

/// Pedido de amizade recebido (`friends.status = pending`), já com o nome de quem enviou.
struct FriendRequest: Identifiable, Equatable {
    let id: String
    let senderID: String
    let name: String
    let avatarURL: String?
}

struct SocialStats: Equatable {
    var friends = 0
    var followers = 0
    var following = 0
}

/// Resposta da RPC `accept_qr_networking`.
struct NetworkingResult: Decodable, Equatable {
    let success: Bool
    let message: String

    init(success: Bool, message: String) { self.success = success; self.message = message }

    enum CodingKeys: String, CodingKey { case success, message }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        success = c.lenientBool(.success) ?? false
        message = c.lenientString(.message) ?? (success ? "Conectados!" : "Não foi possível conectar.")
    }
}

/// Links e códigos de convite (QR "Meu ID" e convite por mensagem).
enum InviteLink {
    /// `https://itacare.app/invite/<id>`: o mesmo formato lido pelo `InviteHandler.jsx` do web.
    static func url(for userID: String) -> URL {
        AppConfig.webBaseURL.appendingPathComponent("invite").appendingPathComponent(userID.lowercased())
    }

    /// Extrai o id de um QR lido: aceita o link completo ou só o UUID. Qualquer outra coisa é inválida.
    static func userID(fromScanned raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = text.range(of: "/invite/") { text = String(text[range.upperBound...]) }
        if let end = text.firstIndex(where: { "?#/".contains($0) }) { text = String(text[..<end]) }
        guard let uuid = UUID(uuidString: text) else { return nil }
        return uuid.uuidString.lowercased()
    }

    /// `joao+iTA` (primeiro nome em minúsculas, só `a-z0-9+`), como no `handleInviteWhatsApp`.
    static func code(forName name: String) -> String {
        let first = name.split(separator: " ").first.map(String.init) ?? ""
        let plain = first.folding(options: .diacriticInsensitive, locale: Locale(identifier: "pt_BR"))
        let cleaned = (plain.lowercased() + "+iTA").filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "+") }
        return cleaned.isEmpty ? "+iTA" : cleaned
    }

    static func message(code: String) -> String {
        "Vem pro +iTA! Use meu código: \(code) e ganhe bônus! \(AppConfig.appDownloadURL.absoluteString)"
    }
}
