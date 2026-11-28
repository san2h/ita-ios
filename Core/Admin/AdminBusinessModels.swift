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
    case week, month, all
    var id: String { rawValue }
    var title: String { switch self { case .week: "7 dias"; case .month: "30 dias"; case .all: "Tudo" } }

    func since(now: Date) -> Date? {
        switch self {
        case .week: now.addingTimeInterval(-7 * 86_400)
        case .month: now.addingTimeInterval(-30 * 86_400)
        case .all: nil
        }
    }
}

struct CheckInRow: Equatable, Decodable {
    let userID: String
    let createdAt: Date

    enum CodingKeys: String, CodingKey { case userID = "user_id", createdAt = "created_at" }

    init(userID: String, createdAt: Date) { self.userID = userID; self.createdAt = createdAt }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let user = c.lenientString(.userID), let date = DateParsing.parse(c.lenientString(.createdAt)) else {
            throw DecodingError.dataCorruptedError(forKey: .userID, in: c, debugDescription: "check-in incompleto")
        }
        userID = user; createdAt = date
    }
}

struct FidelityCustomer: Identifiable, Equatable {
    let userID: String
    let visits: Int
    let lastVisit: Date
    var name: String?
    var id: String { userID }
}

struct FidelityReport: Equatable {
    let totalCheckIns: Int
    let uniqueCustomers: Int
    let returningCustomers: Int
    /// 24 posições: check-ins por hora do dia (America/Bahia).
    let byHour: [Int]
    let topCustomers: [FidelityCustomer]

    var peakHour: Int? {
        guard let max = byHour.max(), max > 0 else { return nil }
        return byHour.firstIndex(of: max)
    }

    var returnRate: Int? {
        uniqueCustomers == 0 ? nil : Int((Double(returningCustomers) / Double(uniqueCustomers) * 100).rounded())
    }

    static func make(from rows: [CheckInRow], topLimit: Int = 10) -> FidelityReport {
        var calendar = EventCalendar.calendar
        calendar.timeZone = EventCalendar.timeZone
        var byHour = Array(repeating: 0, count: 24)
        var perUser: [String: (count: Int, last: Date)] = [:]
        for row in rows {
            byHour[calendar.component(.hour, from: row.createdAt)] += 1
            let key = row.userID.lowercased()
            let current = perUser[key]
            perUser[key] = ((current?.count ?? 0) + 1, max(current?.last ?? .distantPast, row.createdAt))
        }
        let ranked = perUser.map { FidelityCustomer(userID: $0.key, visits: $0.value.count, lastVisit: $0.value.last) }
            .sorted { $0.visits != $1.visits ? $0.visits > $1.visits : $0.lastVisit > $1.lastVisit }
        return FidelityReport(totalCheckIns: rows.count, uniqueCustomers: perUser.count,
                              returningCustomers: perUser.values.filter { $0.count >= 2 }.count,
                              byHour: byHour, topCustomers: Array(ranked.prefix(topLimit)))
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

    enum CodingKeys: String, CodingKey { case success, message }

    init(success: Bool, message: String) { self.success = success; self.message = message }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        success = c.lenientBool(.success) ?? false
        message = c.lenientString(.message) ?? (success ? "Ingresso validado." : "Ingresso inválido.")
    }
}

enum TicketQR {
    /// O QR do ingresso traz só o id. Rejeita links e textos soltos antes de chamar o servidor.
    static func ticketID(fromQR raw: String) -> String? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...64).contains(text.count),
              text.range(of: "^[A-Za-z0-9-]+$", options: .regularExpression) != nil else { return nil }
        return text
    }
}
