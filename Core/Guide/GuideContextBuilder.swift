import Foundation
import Supabase

typealias GuideRecord = [String: AnyJSON]

/// Monta o bloco de contexto (dados reais do app) enviado junto da pergunta.
protocol GuideContextProviding: Sendable {
    func context(agent: GuideAgent, question: String) async -> String
}

/// Texto, classificação e formatação do contexto — port de `guiaIAContext.js`. Tudo puro e testável.
enum GuideContextText {
    static let maxTotalChars = 6500
    static let maxRecords = 6
    static let maxDescriptionChars = 260

    static let stopWords: Set<String> = [
        "a", "o", "os", "as", "um", "uma", "uns", "umas", "de", "do", "da", "dos", "das",
        "em", "no", "na", "nos", "nas", "por", "para", "com", "sem", "sobre", "entre",
        "que", "qual", "quais", "quem", "como", "quando", "onde", "porque", "porquê",
        "me", "mim", "eu", "voce", "voces", "meu", "minha", "seu", "sua", "tem", "tenho",
        "ser", "estar", "fica", "ficam", "perto", "mais", "menos", "melhor", "melhores",
        "bom", "boa", "bons", "boas", "hoje", "amanha", "ontem", "aqui", "ali", "la",
        "itacare", "bahia", "quero", "queria", "gostaria", "pode", "podem", "indica",
        "indicar", "recomenda", "recomendar", "mostra", "mostrar", "existe",
    ]

    static let categoryWords: Set<String> = [
        "restaurante", "restaurantes", "gastronomia", "comida", "comer", "jantar", "almoco",
        "cafe", "cafeteria", "bar", "bares", "pizza", "pizzaria", "hamburguer", "lanchonete",
        "hotel", "hoteis", "pousada", "pousadas", "hostel", "hospedagem", "hospedagens",
        "praia", "praias", "cachoeira", "cachoeiras", "trilha", "trilhas", "mirante", "rios",
        "evento", "eventos", "festa", "show", "agenda", "aluguel", "alugar", "temporada",
        "casa", "apartamento", "imovel", "promocao", "promocoes", "cupom", "desconto",
        "servico", "servicos", "passeio", "passeios", "aula", "aulas", "guia", "guias",
        "surf", "onda", "ondas", "mar", "tempo", "clima", "previsao", "carona", "caronas",
        "motoboy", "entrega", "delivery", "clube", "clubes", "liga", "campeonato",
    ]

    enum Topic: String, CaseIterable {
        case merchants, places, events, rentals, promotions, rides, deliveries, clubs, leagues, campaigns, weather, surf
    }

    static func normalize(_ text: String) -> String { AgentRouter.normalize(text) }

    static func safe(_ value: String?, limit: Int = maxDescriptionChars) -> String {
        guard let value else { return "" }
        let collapsed = value.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return String(collapsed.prefix(limit))
    }

    static func extractTerms(_ question: String) -> [String] {
        let normalized = normalize(question)
        guard let regex = try? NSRegularExpression(pattern: #"[a-z0-9-]{3,}"#) else { return [] }
        let ns = normalized as NSString
        var seen = Set<String>()
        var terms: [String] = []
        for match in regex.matches(in: normalized, range: NSRange(location: 0, length: ns.length)) {
            let term = ns.substring(with: match.range)
            if seen.insert(term).inserted, !stopWords.contains(term) { terms.append(term) }
        }
        return terms
    }

    private static func has(_ pattern: String, in text: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }

    static func classify(_ question: String) -> (topics: [Topic], terms: [String]) {
        let q = normalize(question)
        var topics: [Topic] = []
        func add(_ topic: Topic, _ condition: Bool) { if condition, !topics.contains(topic) { topics.append(topic) } }

        add(.merchants, has(#"restaur|gastronom|comer|jantar|almoco|cafe|cafeteria|bar\b|pizza|pizzaria|hamburg|lanchonete|hotel|pousada|hostel|hosped|farmacia|mercado|loja|servico|passeio|aula|guia turist|massag|transfer|taxi|transporte"#, in: q))
        add(.places, has(#"praia|cachoeira|trilha|mirante|rio\b|ilha|peninsula|pontal|itacarezinho|resende|tiririca|concha|jeribucacu|engenhoca|havai|turismo|visitar|conhecer|o que fazer"#, in: q))
        add(.events, has(#"evento|agenda|show|festa|festival|programacao|acontece|ingresso|ingressos"#, in: q))
        add(.rentals, has(#"aluguel|alugar|temporada|imovel|casa para|apartamento|diaria|diarias|quarto para|hospedagem por"#, in: q))
        add(.promotions, has(#"promoc|cupom|desconto|oferta"#, in: q))
        add(.rides, has(#"carona|caronas|viagem compartilhada"#, in: q))
        add(.deliveries, has(#"delivery|entrega|motoboy"#, in: q))
        add(.clubs, has(#"clube|assinatura|assinante|beneficio|beneficios|ita?coins"#, in: q))
        add(.leagues, has(#"liga|campeonato|torneio|competicao"#, in: q))
        add(.campaigns, has(#"campanha|publicidade|anuncio"#, in: q))
        add(.weather, has(#"clima|tempo|temperatura|previsao do tempo|chuva|chover|vento"#, in: q))
        add(.surf, has(#"surf|surfe|onda|ondas|ondulacao|mare|condicoes do mar|\bmar\b"#, in: q))

        let terms = extractTerms(question)
        if topics.isEmpty, terms.contains(where: { !categoryWords.contains($0) }) {
            topics = [.merchants, .places]
        }
        if topics.isEmpty { topics = [.merchants, .places] }
        return (topics, terms)
    }

    /// Categorias de comércio sugeridas pela pergunta (filtro `category.ilike`).
    static func merchantCategories(for question: String) -> [String] {
        let q = normalize(question)
        var categories: [String] = []
        if has(#"restaur|gastronom|jantar|almoco|comer|pizza|hamburg|lanchonete"#, in: q) {
            categories += ["Restaurante", "Gastronomia", "Alimentação", "Bar", "Pizzaria"]
        }
        if q.contains("hotel") { categories.append("Hotel") }
        if has(#"pousada|hosped"#, in: q) { categories += ["Pousada", "Hospedagem", "Hostel"] }
        if has(#"servico|passeio|guia|aula|turismo|aventura|massag|transfer"#, in: q) {
            categories += ["Serviço", "Turismo", "Passeio", "Aventura"]
        }
        if q.contains("farmacia") { categories.append("Farmácia") }
        if q.contains("mercado") { categories.append("Mercado") }
        return categories
    }

    static func placeCategories(for question: String) -> [String] {
        let q = normalize(question)
        var categories: [String] = []
        if has(#"praia|mar|surfe|surf|onda"#, in: q) { categories += ["Praia", "Praias", "Surf"] }
        if q.contains("cachoeira") { categories.append("Cachoeira") }
        if q.contains("trilha") { categories.append("Trilha") }
        if q.contains("mirante") { categories.append("Mirante") }
        if has(#"rio|ilha|pontal"#, in: q) { categories += ["Rio", "Ilha", "Pontal"] }
        return categories
    }

    // MARK: Valores

    static func string(_ value: AnyJSON?) -> String? {
        switch value {
        case let .string(text)?: return text.isEmpty ? nil : text
        case let .integer(number)?: return String(number)
        case let .double(number)?: return number == number.rounded() ? String(Int(number)) : String(number)
        case let .bool(flag)?: return flag ? "true" : "false"
        case let .array(items)?:
            let parts = items.compactMap { string($0) }
            return parts.isEmpty ? nil : parts.joined(separator: ", ")
        default: return nil
        }
    }

    static func number(_ value: AnyJSON?) -> Double? {
        switch value {
        case let .double(number)?: return number
        case let .integer(number)?: return Double(number)
        case let .string(text)?: return Double(text)
        default: return nil
        }
    }

    static func flag(_ value: AnyJSON?) -> Bool {
        if case let .bool(flag)? = value { return flag }
        return false
    }

    // MARK: Formatação

    static func formatMerchant(_ item: GuideRecord) -> String {
        var parts = ["- \(safe(string(item["name"]), limit: 100))"]
        if let value = string(item["category"]) { parts.append("Categoria: \(safe(value, limit: 80))") }
        if let value = string(item["description"]) { parts.append(safe(value)) }
        if let value = string(item["address"]) { parts.append("Endereço: \(safe(value, limit: 180))") }
        if let value = string(item["phone"]) { parts.append("Telefone: \(safe(value, limit: 50))") }
        if let value = string(item["rating"]) { parts.append("Avaliação cadastrada: \(value)") }
        if flag(item["is_partner"]) { parts.append("Parceiro VIP do app") }
        if let lat = number(item["latitude"]), let lon = number(item["longitude"]) {
            parts.append("GPS: \(lat), \(lon)")
        }
        for (key, label) in [("service_url", "Serviço"), ("reservation_url", "Reserva"), ("menu_url", "Cardápio"), ("shop_url", "Loja")] {
            if let value = string(item[key]) { parts.append("\(label): \(safe(value, limit: 240))") }
        }
        return parts.joined(separator: " | ")
    }

    static func formatPlace(_ item: GuideRecord) -> String {
        var parts = ["- \(safe(string(item["name"]), limit: 120))"]
        if let value = string(item["category"]) { parts.append("Categoria: \(safe(value, limit: 80))") }
        if let value = string(item["address"]) { parts.append("Endereço: \(safe(value, limit: 180))") }
        if let value = string(item["phone"]) { parts.append("Telefone: \(safe(value, limit: 50))") }
        if flag(item["is_partner"]) { parts.append("Parceiro VIP do app") }
        if flag(item["has_delivery"]) { parts.append("Delivery") }
        if string(item["menu_url"]) != nil { parts.append("Possui cardápio cadastrado no app") }
        return parts.joined(separator: " | ")
    }

    static func formatGeneric(_ item: GuideRecord, fields: [(String, String)]) -> String {
        fields.compactMap { key, label -> String? in
            guard let value = string(item[key]) else { return nil }
            return "\(label): \(safe(value, limit: 240))"
        }.joined(separator: " | ")
    }

    /// Corta o contexto em `maxTotalChars` preservando linhas inteiras.
    static func limit(_ blocks: [String]) -> String {
        var result = ""
        for block in blocks where !block.isEmpty {
            let available = maxTotalChars - result.count
            if available <= 0 { break }
            if block.count <= available {
                result += block + "\n\n"
                continue
            }
            var partial = ""
            for line in block.split(separator: "\n", omittingEmptySubsequences: false) {
                if partial.count + line.count + 1 > available { break }
                partial += String(line) + "\n"
            }
            if !partial.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { result += partial + "\n" }
            break
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: Datas (Itacaré = America/Bahia)

    static func nowLine(_ now: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "pt_BR")
        formatter.timeZone = TimeZone(identifier: "America/Bahia")
        formatter.dateFormat = "EEEE, dd 'de' MMMM 'de' yyyy"
        let date = formatter.string(from: now)
        formatter.dateFormat = "HH:mm"
        return "Hoje é \(date), às \(formatter.string(from: now)) (horário de Itacaré-BA)."
    }

    static func isoToday(_ now: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "America/Bahia")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: now)
    }
}

/// Consulta o Supabase (leitura pública com a chave anon) e o Open-Meteo.
/// Falha em qualquer consulta vira lista vazia, como no web: a conversa nunca quebra por falta de contexto.
final class GuideContextBuilder: GuideContextProviding, @unchecked Sendable {
    private let client: SupabaseClient
    private let weather: WeatherServicing

    init(client: SupabaseClient, weather: WeatherServicing) {
        self.client = client
        self.weather = weather
    }

    func context(agent: GuideAgent, question: String) async -> String {
        switch agent {
        case .surf:
            async let places = cityContext("\(question) praias")
            async let conditions = weather.current()
            async let forecast = weather.forecast(days: 7)
            let (placesText, current, days) = await (places, conditions, forecast)
            let currentText = current.map { OpenMeteoWeatherService.promptText(for: $0) }
                ?? "Dados atuais de clima e mar indisponíveis."
            let forecastText = OpenMeteoWeatherService.promptText(
                for: OpenMeteoWeatherService.selectDays(days, question: question)
            )
            return [
                "# AGENTE ESPECIALISTA EM SURF E PRAIAS", placesText, currentText, forecastText,
                """
                IMPORTANTE SOBRE A PRECISÃO:
                A previsão oceanográfica disponível neste módulo utiliza como ponto de referência as coordenadas da Praia da Tiririca.
                Não apresente os valores da Tiririca como se fossem medições individuais de todas as praias.
                Utilize os dados meteorológicos disponíveis e as características cadastradas de cada local.
                Quando não houver dados específicos de uma praia, deixe clara essa limitação.
                """,
            ].filter { !$0.isEmpty }.joined(separator: "\n\n")

        case .clima:
            async let conditions = weather.current()
            async let forecast = weather.forecast(days: 7)
            let (current, days) = await (conditions, forecast)
            return [
                "# AGENTE ESPECIALISTA EM CLIMA",
                current.map { OpenMeteoWeatherService.promptText(for: $0) } ?? "Dados atuais indisponíveis.",
                OpenMeteoWeatherService.promptText(for: OpenMeteoWeatherService.selectDays(days, question: question)),
            ].filter { !$0.isEmpty }.joined(separator: "\n\n")

        case .geral, .app:
            return await cityContext(question)

        case .gastronomia, .hospedagem, .turismo, .eventos, .servicos:
            let hints: [GuideAgent: String] = [
                .gastronomia: "restaurantes",
                .hospedagem: "hotéis pousadas hospedagem",
                .turismo: "praias cachoeiras trilhas passeios",
                .eventos: "eventos",
                .servicos: "serviços passeios aulas profissionais",
            ]
            return await cityContext("\(question) \(hints[agent] ?? "")")
        }
    }

    // MARK: Contexto da cidade

    private func cityContext(_ question: String) async -> String {
        let (topics, terms) = GuideContextText.classify(question)
        var blocks = [
            "# CONTEXTO RECUPERADO PARA ESTA PERGUNTA\n\(GuideContextText.nowLine())",
            "Use os registros abaixo como fonte factual. Não invente nomes, preços, telefones, endereços, horários ou disponibilidade. Se não houver um registro, informe que não encontrou essa informação no cadastro do app.",
        ]

        // Ordem fixa dos blocos (igual ao web); as consultas rodam em paralelo.
        async let merchants = merchantRows(terms, question, enabled: topics.contains(.merchants))
        async let places = placeRows(terms, question, enabled: topics.contains(.places))
        async let events = eventRows(enabled: topics.contains(.events))
        async let rentals = maybe(topics.contains(.rentals),
            client.from("rentals")
                .select("title, description, property_type, bedrooms, bathrooms, beds, max_guests, price_per_night, address, amenities, host_name, checkin, checkout, rules, status")
                .limit(7))
        async let promotions = maybe(topics.contains(.promotions),
            client.from("promotions")
                .select("title, description, start_time, end_time, is_active, is_flash, is_top_ad, coupon_code")
                .eq("is_active", value: true).limit(7))
        async let rides = maybe(topics.contains(.rides),
            client.from("rides")
                .select("driver_name, origin, destination, date, time, seats_available, price_per_seat, status")
                .eq("status", value: "active").limit(7))
        async let clubs = maybe(topics.contains(.clubs),
            client.from("clubs")
                .select("name, description, category, monthly_fee, uses_per_month, benefits, is_active, is_paid, price, member_limit")
                .eq("is_active", value: true).limit(7))
        async let leagues = maybe(topics.contains(.leagues),
            client.from("leagues").select("title, details, prize, status, description").limit(7))
        async let campaigns = maybe(topics.contains(.campaigns),
            client.from("campaigns").select("title, description, status").limit(5))
        async let knowledge = knowledgeRows(terms)

        let (m, p, e, r, pr, ri, c, l, ca, k) = await (merchants, places, events, rentals, promotions, rides, clubs, leagues, campaigns, knowledge)

        if !m.isEmpty { blocks.append("# COMÉRCIOS E SERVIÇOS\n" + m.map(GuideContextText.formatMerchant).joined(separator: "\n")) }
        if !p.isEmpty { blocks.append("# PRAIAS, PONTOS TURÍSTICOS E LOCAIS\n" + p.map(GuideContextText.formatPlace).joined(separator: "\n")) }
        if !e.isEmpty {
            blocks.append("# PRÓXIMOS EVENTOS\n" + e.map { item in
                GuideContextText.formatGeneric(item, fields: [
                    ("title", "Evento"), ("date", "Data"), ("time", "Horário"), ("end_date", "Até"),
                    ("location", "Local"), ("category", "Categoria"), ("price", "Preço"),
                    ("description", "Descrição"), ("ticket_url", "Ingressos"),
                ]) + (GuideContextText.flag(item["is_free"]) ? " | Gratuito" : "")
                    + (GuideContextText.flag(item["is_featured"]) ? " | Destaque" : "")
            }.joined(separator: "\n"))
        }
        if !r.isEmpty {
            blocks.append("# IMÓVEIS PARA ALUGUEL\n" + r.map { GuideContextText.formatGeneric($0, fields: [
                ("title", "Imóvel"), ("property_type", "Tipo"), ("bedrooms", "Quartos"), ("beds", "Camas"),
                ("bathrooms", "Banheiros"), ("max_guests", "Capacidade"), ("price_per_night", "Preço por noite"),
                ("address", "Endereço"), ("amenities", "Comodidades"), ("checkin", "Check-in"),
                ("checkout", "Check-out"), ("status", "Status"),
            ]) }.joined(separator: "\n"))
        }
        if !pr.isEmpty {
            blocks.append("# PROMOÇÕES ATIVAS\n" + pr.map { GuideContextText.formatGeneric($0, fields: [
                ("title", "Promoção"), ("description", "Descrição"), ("coupon_code", "Cupom"),
                ("start_time", "Início"), ("end_time", "Fim"),
            ]) }.joined(separator: "\n"))
        }
        if !ri.isEmpty {
            blocks.append("# CARONAS ATIVAS\n" + ri.map { GuideContextText.formatGeneric($0, fields: [
                ("origin", "Origem"), ("destination", "Destino"), ("date", "Data"), ("time", "Horário"),
                ("driver_name", "Motorista"), ("price_per_seat", "Preço por assento"), ("seats_available", "Vagas"),
            ]) }.joined(separator: "\n"))
        }
        if !c.isEmpty {
            blocks.append("# CLUBES ATIVOS\n" + c.map { GuideContextText.formatGeneric($0, fields: [
                ("name", "Clube"), ("category", "Categoria"), ("description", "Descrição"), ("price", "Preço"),
                ("monthly_fee", "Mensalidade"), ("uses_per_month", "Usos por mês"), ("benefits", "Benefícios"),
                ("member_limit", "Limite de membros"),
            ]) }.joined(separator: "\n"))
        }
        if !l.isEmpty {
            blocks.append("# LIGAS E CAMPEONATOS\n" + l.map { GuideContextText.formatGeneric($0, fields: [
                ("title", "Liga"), ("status", "Status"), ("prize", "Prêmio"), ("details", "Detalhes"), ("description", "Descrição"),
            ]) }.joined(separator: "\n"))
        }
        if !ca.isEmpty {
            blocks.append("# CAMPANHAS\n" + ca.map { GuideContextText.formatGeneric($0, fields: [
                ("title", "Campanha"), ("status", "Status"), ("description", "Descrição"),
            ]) }.joined(separator: "\n"))
        }
        if !k.isEmpty {
            blocks.append("# CONHECIMENTO ESPECÍFICO DO APP\n" + k.map { item in
                "- \(GuideContextText.safe(GuideContextText.string(item["topic"]), limit: 80)) / \(GuideContextText.safe(GuideContextText.string(item["title"]), limit: 120)): \(GuideContextText.safe(GuideContextText.string(item["content"]), limit: 600))"
            }.joined(separator: "\n"))
        }
        if topics.contains(.deliveries) {
            blocks.append("# ENTREGAS\nO app +iTACARÉ oferece serviço de entregas rápidas do tipo motoboy. Consulte a disponibilidade e os valores diretamente no app.")
        }
        return GuideContextText.limit(blocks)
    }

    // MARK: Consultas

    private func rows(_ query: PostgrestTransformBuilder) async -> [GuideRecord] {
        do {
            let response: PostgrestResponse<[GuideRecord]> = try await query.execute()
            return response.value
        } catch {
            return []
        }
    }

    private func maybe(_ enabled: Bool, _ query: PostgrestTransformBuilder) async -> [GuideRecord] {
        enabled ? await rows(query) : []
    }

    private func dedupe(_ groups: [[GuideRecord]], limit: Int = GuideContextText.maxRecords) -> [GuideRecord] {
        var seen = Set<String>()
        var result: [GuideRecord] = []
        for group in groups {
            for item in group {
                let key = GuideContextText.string(item["id"]) ?? GuideContextText.string(item["name"])
                    ?? GuideContextText.string(item["title"]) ?? "\(item)"
                if seen.insert(key).inserted { result.append(item) }
                if result.count >= limit { return result }
            }
        }
        return result
    }

    private func nameTerms(_ terms: [String]) -> [String] {
        Array(terms.filter { !GuideContextText.categoryWords.contains($0) }.prefix(2))
    }

    private func merchantRows(_ terms: [String], _ question: String, enabled: Bool) async -> [GuideRecord] {
        guard enabled else { return [] }
        let columns = "name, category, description, address, latitude, longitude, rating, phone, is_partner, reservation_url, menu_url, shop_url, service_url"
        var groups: [[GuideRecord]] = []
        for term in nameTerms(terms) {
            groups.append(await rows(client.from("merchants").select(columns).ilike("name", pattern: "%\(term)%").limit(4)))
        }
        let categories = GuideContextText.merchantCategories(for: question)
        if !categories.isEmpty {
            let filter = categories.map { "category.ilike.%\($0)%" }.joined(separator: ",")
            groups.append(await rows(client.from("merchants").select(columns).or(filter)
                .order("is_partner", ascending: false)
                .order("rating", ascending: false)
                .limit(GuideContextText.maxRecords)))
        }
        var found = dedupe(groups)
        if found.isEmpty {
            found = await rows(client.from("merchants").select(columns)
                .order("is_partner", ascending: false).order("rating", ascending: false).limit(5))
        }
        return found
    }

    private func placeRows(_ terms: [String], _ question: String, enabled: Bool) async -> [GuideRecord] {
        guard enabled else { return [] }
        let columns = "name, category, address, is_partner, has_delivery, phone, menu_url, image_url"
        var groups: [[GuideRecord]] = []
        for term in nameTerms(terms) {
            groups.append(await rows(client.from("places").select(columns).ilike("name", pattern: "%\(term)%").limit(4)))
        }
        let categories = GuideContextText.placeCategories(for: question)
        if !categories.isEmpty {
            let filter = categories.map { "category.ilike.%\($0)%" }.joined(separator: ",")
            groups.append(await rows(client.from("places").select(columns).or(filter).limit(GuideContextText.maxRecords)))
        }
        var found = dedupe(groups)
        if found.isEmpty {
            found = await rows(client.from("places").select(columns).order("name").limit(5))
        }
        return found
    }

    private func eventRows(enabled: Bool) async -> [GuideRecord] {
        guard enabled else { return [] }
        return await rows(client.from("events")
            .select("title, description, date, end_date, time, location, category, price, is_free, ticket_url, is_featured")
            .gte("date", value: GuideContextText.isoToday())
            .order("date", ascending: true)
            .limit(8))
    }

    private func knowledgeRows(_ terms: [String]) async -> [GuideRecord] {
        let names = nameTerms(terms)
        guard !names.isEmpty else { return [] }
        let filter = names.flatMap { ["topic.ilike.%\($0)%", "title.ilike.%\($0)%", "content.ilike.%\($0)%"] }.joined(separator: ",")
        return await rows(client.from("ai_knowledge").select("topic, title, content, priority")
            .eq("is_active", value: true).or(filter)
            .order("priority", ascending: false).limit(5))
    }
}
