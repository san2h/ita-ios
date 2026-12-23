import Foundation

// MARK: Aviso de promoção

/// Aviso de promoção ("Cerveja em dobro até as 19h"). Sem cobrança: vira uma linha em `merchant_promotions`
/// do tipo `push_general`, que a Home mostra como alerta com contagem regressiva.
struct PromotionNoticeDraft: Equatable {
    var merchantID = ""
    var title = ""
    var description = ""
    var discountText = ""
    var durationHours = 6

    static let durations = [1, 2, 3, 6, 12, 24, 48, 72]

    var validationError: String? {
        if merchantID.isEmpty { return "Escolha o comércio." }
        if title.trimmingCharacters(in: .whitespaces).count < 3 { return "Escreva o título do aviso." }
        if !(1...72).contains(durationHours) { return "A duração vai de 1 a 72 horas." }
        return nil
    }
}

// MARK: Notas fiscais (Finanças)

/// Linha de `financial_receipts`.
struct FinancialReceipt: Identifiable, Equatable, Decodable {
    let id: String
    let createdAt: Date?
    let merchantName: String
    let totalValue: Double
    let status: String
    let imageURL: String?

    enum CodingKeys: String, CodingKey {
        case id, status
        case createdAt = "created_at", merchantName = "merchant_name", totalValue = "total_value", imageURL = "image_url"
    }

    init(id: String, createdAt: Date? = nil, merchantName: String, totalValue: Double, status: String = "processed", imageURL: String? = nil) {
        self.id = id; self.createdAt = createdAt; self.merchantName = merchantName
        self.totalValue = totalValue; self.status = status; self.imageURL = imageURL
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.id) else { throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "sem id") }
        self.id = id
        createdAt = DateParsing.parse(c.lenientString(.createdAt))
        merchantName = c.lenientString(.merchantName) ?? "Desconhecido"
        totalValue = c.lenientDouble(.totalValue) ?? 0
        status = c.lenientString(.status) ?? "processed"
        imageURL = c.lenientString(.imageURL)
    }
}

struct ReceiptForm: Equatable {
    var merchantName = ""
    var valueText = ""
    var rawText = ""

    var isEmpty: Bool { merchantName.isEmpty && valueText.isEmpty && rawText.isEmpty }

    /// Valor numérico (aceita "1.234,56", "R$ 12,50" e "12.50").
    var value: Double? { ReceiptParser.number(from: valueText) }

    var validationError: String? {
        guard let value, value > 0 else { return "Informe o valor total (ex.: 150,00)." }
        if value >= 1_000_000 { return "Valor alto demais. Confira a vírgula." }
        return nil
    }
}

/// Extrai total e estabelecimento do texto de um cupom (mesma lógica de 3 níveis do web, `FinanceTab.extractSmartData`).
enum ReceiptParser {
    private static let amount = #"(\d{1,3}(?:\.\d{3})*,\d{2}|\d+\.\d{2})"#

    static func number(from text: String) -> Double? {
        let cleaned = text.replacingOccurrences(of: "R$", with: "")
            .filter { !$0.isWhitespace }
        guard !cleaned.isEmpty else { return nil }
        if cleaned.contains(",") {
            return Double(cleaned.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: "."))
        }
        return Double(cleaned)
    }

    private static func firstGroup(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range), match.numberOfRanges > 1,
              let r = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[r])
    }

    static func total(in text: String) -> String? {
        // Nível 1: "TOTAL R$ 12,50" na mesma linha. SUBTOTAL só vale se não houver outro total.
        let keywords = #"(VALOR TOTAL|TOTAL R\$|TOTAL|A PAGAR|TOTAL PAGAR|SUBTOTAL|VALOR PAGO)"#
        let inline = keywords + #"\s*[:$-]?\s*R?\$\s*"# + amount
        if let regex = try? NSRegularExpression(pattern: inline, options: [.caseInsensitive]) {
            var subtotal: String?
            for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                guard match.numberOfRanges > 2, let k = Range(match.range(at: 1), in: text), let v = Range(match.range(at: 2), in: text) else { continue }
                if text[k].uppercased() == "SUBTOTAL" { subtotal = subtotal ?? String(text[v]); continue }
                return String(text[v])
            }
            if let subtotal { return subtotal }
        }
        // Nível 2: o valor vem algumas linhas depois da palavra TOTAL.
        let multiline = #"(?:VALOR TOTAL|TOTAL|VALOR PAGO)[\s\S]{1,120}?(?:\n|\s|^)(\d{1,3}(?:\.\d{3})*,\d{2})(?:\n|\s|$)"#
        if let hit = firstGroup(multiline, in: text) { return hit }
        // Nível 3: maior valor que aparece sozinho numa linha.
        var best: (value: Double, text: String)?
        for line in text.split(whereSeparator: \.isNewline) {
            let clean = line.trimmingCharacters(in: .whitespaces)
            guard clean.range(of: "^" + amount + "$", options: .regularExpression) != nil,
                  let value = number(from: clean), value < 100_000 else { continue }
            if best == nil || value > best!.value { best = (value, clean) }
        }
        return best?.text
    }

    /// Primeira linha com mais de 3 caracteres que não seja cabeçalho técnico.
    static func merchant(in text: String) -> String {
        for line in text.split(whereSeparator: \.isNewline) {
            let clean = line.trimmingCharacters(in: .whitespaces)
            guard clean.count > 3 else { continue }
            let lower = clean.lowercased()
            if lower.contains("texto bruto") || lower.contains("cód") { continue }
            return clean
        }
        return ""
    }

    static func form(from text: String) -> ReceiptForm {
        ReceiptForm(merchantName: merchant(in: text), valueText: total(in: text) ?? "", rawText: text)
    }
}

/// CSV do histórico (cabeçalhos iguais aos do web), aberto sem erro no Excel e no Google Planilhas.
enum ReceiptCSV {
    static let headers = ["ID", "Data Lançamento", "Horário", "Estabelecimento", "Valor Total (R$)", "Status", "Link Imagem"]

    /// Aspas quando preciso; texto que começa com `= + - @` ganha `'` para não virar fórmula na planilha.
    static func field(_ raw: String) -> String {
        var text = raw
        if let first = text.first, "=+-@".contains(first) { text = "'" + text }
        if text.contains(",") || text.contains("\"") || text.contains("\n") || text.contains("\r") {
            return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return text
    }

    static func make(_ receipts: [FinancialReceipt]) -> String {
        let day = DateFormatter(); day.locale = Locale(identifier: "pt_BR"); day.timeZone = EventCalendar.timeZone; day.dateFormat = "dd/MM/yyyy"
        let hour = DateFormatter(); hour.locale = Locale(identifier: "pt_BR"); hour.timeZone = EventCalendar.timeZone; hour.dateFormat = "HH:mm"
        var lines = [headers.joined(separator: ",")]
        for r in receipts {
            let columns = [r.id, r.createdAt.map(day.string(from:)) ?? "", r.createdAt.map(hour.string(from:)) ?? "",
                           r.merchantName, String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), r.totalValue),
                           r.status, r.imageURL ?? "Sem Imagem"]
            lines.append(columns.map(field).joined(separator: ","))
        }
        return "\u{FEFF}" + lines.joined(separator: "\r\n")
    }
}

// MARK: Fidelidade (métricas reais de check-in)

enum FidelityPeriod: String, CaseIterable, Identifiable {
    case week, month, year
    var id: String { rawValue }
    var title: String { switch self { case .week: "7 dias"; case .month: "30 dias"; case .year: "1 ano" } }
    var days: Int { switch self { case .week: 7; case .month: 30; case .year: 365 } }
}

struct FidelityCustomer: Identifiable, Equatable, Decodable {
    let userID: String
    /// O servidor só entrega o primeiro nome e a inicial do sobrenome.
    let name: String
    let visits: Int
    let stamps: Int
    let level: LoyaltyLevel
    let isCardFull: Bool
    let lastVisit: Date?
    var id: String { userID }

    enum CodingKeys: String, CodingKey {
        case userID = "user_id", name = "nome", visits = "visitas", stamps = "selos", level = "nivel", isCardFull = "completo", lastVisit = "ultima_visita"
    }

    init(userID: String, name: String, visits: Int, stamps: Int = 0, level: LoyaltyLevel = .bronze, isCardFull: Bool = false, lastVisit: Date? = nil) {
        self.userID = userID; self.name = name; self.visits = visits; self.stamps = stamps; self.level = level
        self.isCardFull = isCardFull; self.lastVisit = lastVisit
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.userID) else { throw DecodingError.dataCorruptedError(forKey: .userID, in: c, debugDescription: "cliente sem id") }
        userID = id
        name = c.lenientString(.name) ?? "Cliente"
        visits = c.lenientInt(.visits) ?? 0
        stamps = c.lenientInt(.stamps) ?? 0
        level = LoyaltyLevel(code: c.lenientString(.level))
        isCardFull = c.lenientBool(.isCardFull) ?? false
        lastVisit = DateParsing.parse(c.lenientString(.lastVisit))
    }
}

/// Resposta de `fidelidade_metricas` (contas feitas no banco).
struct FidelityReport: Equatable, Decodable {
    var members = 0
    var newMembers = 0
    var visits = 0
    var returning = 0
    var returnRate: Double = 0
    var redeemed = 0
    /// 24 posições: visitas por hora do dia (America/Bahia).
    var byHour = Array(repeating: 0, count: 24)

    private struct Hour: Decodable { let hora: Int; let visitas: Int }

    enum CodingKeys: String, CodingKey {
        case members = "membros", newMembers = "novos", visits = "visitas", returning = "recorrentes", returnRate = "taxa_retorno"
        case redeemed = "resgates", byHour = "por_hora"
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        members = c.lenientInt(.members) ?? 0
        newMembers = c.lenientInt(.newMembers) ?? 0
        visits = c.lenientInt(.visits) ?? 0
        returning = c.lenientInt(.returning) ?? 0
        returnRate = c.lenientDouble(.returnRate) ?? 0
        redeemed = c.lenientInt(.redeemed) ?? 0
        for item in (try? c.decode([Hour].self, forKey: .byHour)) ?? [] where byHour.indices.contains(item.hora) { byHour[item.hora] = item.visitas }
    }

    var peakHour: Int? {
        guard let max = byHour.max(), max > 0 else { return nil }
        return byHour.firstIndex(of: max)
    }
}

// MARK: Portaria de eventos

struct TicketStats: Equatable {
    let total: Int
    let used: Int
}

struct DoorResult: Equatable, Decodable {
    let success: Bool
    let message: String

    enum CodingKeys: String, CodingKey { case success = "ok", message = "mensagem", buyer = "comprador", tickets = "ingressos_no_pedido" }

    init(success: Bool, message: String) { self.success = success; self.message = message }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        success = c.lenientBool(.success) ?? false
        var lines = [c.lenientString(.message) ?? (success ? "Ingresso validado." : "Ingresso inválido.")]
        if let buyer = c.lenientString(.buyer), !buyer.isEmpty { lines.append("Comprador: \(buyer)") }
        if let count = c.lenientInt(.tickets), count > 1 { lines.append("Pedido com \(count) ingressos") }
        message = lines.joined(separator: "\n")
    }
}

enum TicketQR {
    /// O QR do ingresso traz o código (ou o id, ou `MI-…` do WhatsApp). Rejeita links e textos soltos antes de chamar o servidor.
    static func ticketID(fromQR raw: String) -> String? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...64).contains(text.count),
              text.range(of: "^[A-Za-z0-9-]+$", options: .regularExpression) != nil else { return nil }
        return text
    }
}
