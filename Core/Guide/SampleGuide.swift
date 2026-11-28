#if DEBUG
import Foundation

/// Conversa fictícia para os prints do CI (nomes inventados, nenhum dado real).
struct NeverRespondingLLM: GuideLLMServicing {
    func complete(messages: [GuideWireMessage], agent: GuideAgent) async throws -> String {
        try await Task.sleep(nanoseconds: .max)
        return ""
    }
}

struct EmptyContext: GuideContextProviding {
    func context(agent: GuideAgent, question: String) async -> String { "" }
}

extension GuideChatViewModel {
    @MainActor
    static func sample(loading: Bool = false) -> GuideChatViewModel {
        let messages = [
            welcome,
            GuideMessage(role: .user, text: "Onde comer moqueca perto de mim?"),
            GuideMessage(role: .assistant, text: """
            Duas boas opções:
            - **Casa da Moqueca Exemplo** (parceiro VIP) — Rua Exemplo, 100, Centro.
            - **Sabor da Praia Exemplo** — Av. Exemplo, 25, Ribeira. Tem delivery.

            [MAP:Restaurantes|Ver no mapa] [PREVIEW:/events|Ver agenda de eventos]
            """),
            GuideMessage(role: .user, text: "E como está o mar amanhã?"),
        ]
        let model = GuideChatViewModel(
            llm: NeverRespondingLLM(), context: EmptyContext(),
            messages: loading ? messages : messages + [
                GuideMessage(role: .assistant, text: "Amanhã: ondas de 1.2m, período 10s, swell SE, vento 6kt de NNE. Boas condições na Tiririca pela manhã.")
            ]
        )
        if loading { model.send("Qual a melhor praia para iniciantes?") }
        return model
    }
}
#endif
