import Foundation

/// Promoção de comércio. Duas tabelas parecidas alimentam a Home:
/// `merchant_promotions` (banner do topo e "Promoções ativas") e `promotions` ("Alertas de desconto").
struct Promotion: Identifiable, Hashable, Decodable {
    let id: String
    var title: String
    var description: String?
    var imageURL: String?
    var merchantName: String?
    var couponCode: String?
    var discountValue: String?
    /// `push_general` = alerta urgente (faixa amarela com contagem regressiva).
    var promoType: String?
    var createdAt: Date?
    var durationHours: Int?
    /// Fim fixo (tabela `promotions`).
    var endTime: Date?

    enum CodingKeys: String, CodingKey {
        case id, title, description, merchants
        case imageURL = "image_url"
        case couponCode = "coupon_code"
        case discountValue = "discount_value"
        case promoType = "promo_type"
        case createdAt = "created_at"
        case durationHours = "duration_hours"
        case endTime = "end_time"
    }

    private struct MerchantName: Decodable { let name: String? }

    init(id: String, title: String, description: String? = nil, imageURL: String? = nil,
         merchantName: String? = nil, couponCode: String? = nil, discountValue: String? = nil,
         promoType: String? = nil, createdAt: Date? = nil, durationHours: Int? = nil, endTime: Date? = nil) {
        self.id = id
        self.title = title
        self.description = description
        self.imageURL = imageURL
        self.merchantName = merchantName
        self.couponCode = couponCode
        self.discountValue = discountValue
        self.promoType = promoType
        self.createdAt = createdAt
        self.durationHours = durationHours
        self.endTime = endTime
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.id) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "Promoção sem id")
        }
        self.id = id
        title = c.lenientString(.title) ?? ""
        description = c.lenientString(.description)
        imageURL = c.lenientString(.imageURL)
        couponCode = c.lenientString(.couponCode)
        discountValue = c.lenientString(.discountValue)
        promoType = c.lenientString(.promoType)
        createdAt = DateParsing.parse(c.lenientString(.createdAt))
        durationHours = c.lenientInt(.durationHours)
        endTime = DateParsing.parse(c.lenientString(.endTime))
        // `merchants(name)`: objeto (relação 1-1) ou lista com um item.
        if let one = (try? c.decodeIfPresent(MerchantName.self, forKey: .merchants)) ?? nil {
            merchantName = one.name
        } else if let many = (try? c.decodeIfPresent([MerchantName].self, forKey: .merchants)) ?? nil {
            merchantName = many.first?.name
        }
    }

    var isUrgentAlert: Bool { promoType == "push_general" }

    /// Fim da promoção: `end_time` fixo ou `created_at + duration_hours` (padrão 24 h nos alertas, como no web).
    var expirationDate: Date? {
        if let endTime { return endTime }
        guard isUrgentAlert, let createdAt else { return nil }
        return createdAt.addingTimeInterval(TimeInterval((durationHours ?? 24) * 3600))
    }

    func isExpired(at now: Date = Date()) -> Bool {
        guard let expirationDate else { return false }
        return expirationDate <= now
    }

    /// "2h 05m 09s" (alertas) — "Expirado" quando passou.
    static func countdownText(until date: Date, now: Date = Date()) -> String {
        let seconds = Int(date.timeIntervalSince(now))
        guard seconds > 0 else { return "Expirado" }
        return "\(seconds / 3600)h \(String(format: "%02d", seconds % 3600 / 60))m \(String(format: "%02d", seconds % 60))s"
    }

    /// "em 35 min", "em 3h", "em 2 dias" (alertas de desconto).
    static func relativeEndText(_ date: Date, now: Date = Date()) -> String {
        let minutes = Int((date.timeIntervalSince(now) / 60).rounded())
        if minutes < 0 { return "Expirado" }
        if minutes < 60 { return "em \(minutes) min" }
        let hours = Int((Double(minutes) / 60).rounded())
        if hours < 24 { return "em \(hours)h" }
        return "em \(Int((Double(hours) / 24).rounded())) dias"
    }
}
