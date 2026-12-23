import Foundation

enum LoyaltyLevel: String {
    case bronze, prata, ouro

    init(code: String?) { self = LoyaltyLevel(rawValue: code ?? "") ?? .bronze }

    var title: String { switch self { case .bronze: "Bronze"; case .prata: "Prata"; case .ouro: "Ouro" } }
    var emoji: String { switch self { case .bronze: "🥉"; case .prata: "🥈"; case .ouro: "🥇" } }
}

/// Cartão de selos do usuário em um comércio (`fidelidade_meus_cartoes`).
struct LoyaltyCard: Identifiable, Equatable, Decodable {
    let merchantID: String
    var merchantName: String
    var stamps: Int
    var goal: Int
    var reward: String
    var visits: Int
    var redeemed: Int
    var isFull: Bool
    var isActive: Bool
    var level: LoyaltyLevel
    var levelBenefit: String?
    var nextLevel: LoyaltyLevel?
    var visitsToNextLevel: Int?
    var id: String { merchantID }

    enum CodingKeys: String, CodingKey {
        case merchantID = "merchant_id", merchantName = "comercio", stamps = "selos", goal = "meta", reward = "brinde", visits = "visitas"
        case redeemed = "resgates", isFull = "completo", isActive = "ativo", level = "nivel", levelBenefit = "beneficio_do_nivel"
        case nextLevel = "proximo_nivel", visitsToNextLevel = "faltam_visitas"
    }

    init(merchantID: String, merchantName: String, stamps: Int, goal: Int, reward: String, visits: Int = 0, redeemed: Int = 0, isActive: Bool = true,
         level: LoyaltyLevel = .bronze, levelBenefit: String? = nil, nextLevel: LoyaltyLevel? = nil, visitsToNextLevel: Int? = nil) {
        self.merchantID = merchantID; self.merchantName = merchantName; self.stamps = stamps; self.goal = goal; self.reward = reward
        self.visits = visits; self.redeemed = redeemed; isFull = stamps >= goal; self.isActive = isActive; self.level = level
        self.levelBenefit = levelBenefit; self.nextLevel = nextLevel; self.visitsToNextLevel = visitsToNextLevel
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.merchantID) else {
            throw DecodingError.dataCorruptedError(forKey: .merchantID, in: c, debugDescription: "Cartão sem comércio")
        }
        merchantID = id
        merchantName = c.lenientString(.merchantName) ?? "Comércio"
        stamps = max(0, c.lenientInt(.stamps) ?? 0)
        goal = min(30, max(1, c.lenientInt(.goal) ?? 10))
        reward = c.lenientString(.reward) ?? ""
        visits = c.lenientInt(.visits) ?? 0
        redeemed = c.lenientInt(.redeemed) ?? 0
        isFull = c.lenientBool(.isFull) ?? false
        isActive = c.lenientBool(.isActive) ?? true
        level = LoyaltyLevel(code: c.lenientString(.level))
        levelBenefit = c.lenientString(.levelBenefit)
        nextLevel = c.lenientString(.nextLevel).flatMap(LoyaltyLevel.init(rawValue:))
        visitsToNextLevel = c.lenientInt(.visitsToNextLevel)
    }
}

struct LoyaltyNotice: Identifiable, Equatable, Decodable {
    let id: String
    let merchantName: String
    let title: String
    let message: String
    let date: Date?
    var isRead: Bool

    enum CodingKeys: String, CodingKey { case id, merchantName = "comercio", title = "titulo", message = "mensagem", date = "criado_em", isRead = "lido" }

    init(id: String, merchantName: String, title: String, message: String, date: Date? = nil, isRead: Bool = false) {
        self.id = id; self.merchantName = merchantName; self.title = title; self.message = message; self.date = date; self.isRead = isRead
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.id) else { throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "Aviso sem id") }
        self.id = id
        merchantName = c.lenientString(.merchantName) ?? "Comércio"
        title = c.lenientString(.title) ?? "Aviso"
        message = c.lenientString(.message) ?? ""
        date = DateParsing.parse(c.lenientString(.date))
        isRead = c.lenientBool(.isRead) ?? false
    }
}

struct LoyaltyPromotion: Identifiable, Equatable, Decodable {
    let id: String
    let title: String
    let details: String?
    let minLevel: LoyaltyLevel
    let validUntil: Date?

    enum CodingKeys: String, CodingKey { case id, title = "titulo", details = "descricao", minLevel = "nivel_minimo", validUntil = "valida_ate" }

    init(id: String, title: String, details: String? = nil, minLevel: LoyaltyLevel = .bronze, validUntil: Date? = nil) {
        self.id = id; self.title = title; self.details = details; self.minLevel = minLevel; self.validUntil = validUntil
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.id) else { throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "Promoção sem id") }
        self.id = id
        title = c.lenientString(.title) ?? "Promoção"
        details = c.lenientString(.details)
        minLevel = LoyaltyLevel(code: c.lenientString(.minLevel))
        validUntil = DateParsing.parse(c.lenientString(.validUntil))
    }
}

/// QR do cliente para o caixa ler: vale 2 minutos e uma leitura.
struct LoyaltyCustomerCode: Equatable, Decodable {
    let code: String
    let expiresAt: Date

    enum CodingKeys: String, CodingKey { case code = "codigo", expiresAt = "expira_em" }

    init(code: String, expiresAt: Date) { self.code = code; self.expiresAt = expiresAt }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let code = c.lenientString(.code), let date = DateParsing.parse(c.lenientString(.expiresAt)) else {
            throw DecodingError.dataCorruptedError(forKey: .code, in: c, debugDescription: "Código inválido")
        }
        self.code = code; expiresAt = date
    }

    var qrText: String { "ITAFIEL:\(code)" }
}

/// Resposta de `fidelidade_entrar_por_qr`.
struct LoyaltyVisit: Equatable, Decodable {
    let isOK: Bool
    let isRegistered: Bool
    let reason: String?
    let xp: Int
    let leveledUp: Bool
    let card: LoyaltyCard?

    enum CodingKeys: String, CodingKey { case isOK = "ok", isRegistered = "registrada", reason = "motivo", xp, leveledUp = "subiu_nivel" }

    init(isOK: Bool, isRegistered: Bool = false, reason: String? = nil, xp: Int = 0, leveledUp: Bool = false, card: LoyaltyCard? = nil) {
        self.isOK = isOK; self.isRegistered = isRegistered; self.reason = reason; self.xp = xp; self.leveledUp = leveledUp; self.card = card
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        isOK = c.lenientBool(.isOK) ?? false
        isRegistered = c.lenientBool(.isRegistered) ?? false
        reason = c.lenientString(.reason)
        xp = c.lenientInt(.xp) ?? 0
        leveledUp = c.lenientBool(.leveledUp) ?? false
        card = try? LoyaltyCard(from: decoder)
    }

    var title: String {
        if isRegistered { return "Visita registrada!" }
        return isOK ? (card?.merchantName ?? "Programa de fidelidade") : "Não foi possível entrar"
    }

    var message: String {
        guard isRegistered else { return Self.reasons[reason ?? ""] ?? (isOK ? "Você está no programa." : "Tente de novo.") }
        var lines: [String] = []
        if let card {
            lines.append(card.isFull ? "Cartão cheio em \(card.merchantName)! Mostre ao caixa para pegar: \(card.reward)."
                         : "\(card.merchantName): \(card.stamps) de \(card.goal) selos.")
        }
        if leveledUp, let card { lines.append("Você subiu para o nível \(card.level.title)!") }
        if xp > 0 { lines.append("+\(xp) XP") }
        return lines.joined(separator: "\n")
    }

    static let reasons = [
        "sem_gps": "Você entrou no programa. Para ganhar a visita de hoje, ative a localização e leia o QR de novo no local.",
        "longe": "Você entrou no programa, mas a visita só vale perto do comércio. Leia o QR de novo quando estiver lá.",
        "sem_local": "Você entrou no programa. Este comércio ainda não tem localização cadastrada, então a visita será registrada pelo caixa.",
        "ja_visitou_hoje": "A visita de hoje já foi registrada. Volte amanhã para ganhar mais um selo.",
        "programa_inativo": "O programa de fidelidade deste comércio está pausado.",
    ]
}
