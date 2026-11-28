import Foundation

/// Especialidades do Guia IA (mesmas do `agentRouter.js`; o servidor `llm-chat` ajusta o perfil por agente).
enum GuideAgent: String, CaseIterable {
    case surf, gastronomia, hospedagem, turismo, eventos, servicos, clima, app, geral
}

/// Classificação local da intenção. É o `classificarLocal` do app web, que lá é só fallback do JEV.
/// No iOS ele é o único classificador: o JEV exige uma chave de API que não pode ficar dentro do app.
/// A ordem das regras importa (surf vence praia/turismo), igual ao web.
enum AgentRouter {
    static func classify(_ question: String) -> GuideAgent {
        let q = normalize(question)

        if matches(#"surf|surfe|surfar|swell|ondas?|arrebentacao|condicoes do mar"#, q) { return .surf }
        if matches(#"restaurante|gastronom|jantar|almoco|comer|pizza|pizzaria|hamburg|cafeteria|cardapio"#, q) { return .gastronomia }
        if matches(#"hotel|pousada|hostel|hospedagem|hospedar|aluguel|temporada|imovel"#, q) { return .hospedagem }
        if matches(#"evento|festa|show|festival|agenda|ingresso|programacao"#, q) { return .eventos }
        if matches(#"motoboy|delivery|entrega|carona|transfer|servico|aula|guia turistico"#, q) { return .servicos }
        if matches(#"clima|temperatura|previsao do tempo|chuva|chover"#, q) { return .clima }
        if matches(#"praia|cachoeira|trilha|passeio|mirante|visitar|turismo|o que fazer"#, q) { return .turismo }
        if matches(#"itacoins|clube|assinatura|aplicativo|app|cadastro|conta|perfil"#, q) { return .app }
        return .geral
    }

    static func normalize(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_BR"))
    }

    private static func matches(_ pattern: String, _ text: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }
}
