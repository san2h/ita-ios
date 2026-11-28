import Foundation
import Observation

struct GuideMessage: Identifiable, Equatable {
    enum Role: Equatable { case user, assistant }

    let id: UUID
    let role: Role
    let text: String
    var isError = false
    var isWelcome = false

    init(id: UUID = UUID(), role: Role, text: String, isError: Bool = false, isWelcome: Bool = false) {
        self.id = id
        self.role = role
        self.text = text
        self.isError = isError
        self.isWelcome = isWelcome
    }
}

@MainActor
@Observable
final class GuideChatViewModel {
    /// Quantas mensagens anteriores seguem para o modelo (igual ao web: as últimas 6).
    static let historyLimit = 6

    private(set) var messages: [GuideMessage]
    private(set) var isLoading = false
    var input = ""

    private let llm: GuideLLMServicing
    private let context: GuideContextProviding
    private var lastAgent: GuideAgent?
    private var task: Task<Void, Never>?

    init(llm: GuideLLMServicing, context: GuideContextProviding, messages: [GuideMessage]? = nil) {
        self.llm = llm
        self.context = context
        self.messages = messages ?? [Self.welcome]
    }

    static var welcome: GuideMessage {
        GuideMessage(role: .assistant, text: GuideSystemPrompt.welcomeMessage, isWelcome: true)
    }

    var showsSuggestions: Bool { messages.count == 1 && messages[0].isWelcome }
    var canSend: Bool { !isLoading && !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// Envia a pergunta. Retorna na hora; a resposta chega depois (`isLoading` indica o andamento).
    func send(_ rawText: String? = nil) {
        let text = (rawText ?? input).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isLoading else { return }
        input = ""
        messages.append(GuideMessage(role: .user, text: text))
        start(question: text)
    }

    func retry() {
        guard !isLoading, let last = messages.last, last.isError,
              let question = messages.last(where: { $0.role == .user })?.text else { return }
        messages.removeLast()
        start(question: question)
    }

    func reset() {
        task?.cancel()
        task = nil
        isLoading = false
        lastAgent = nil
        input = ""
        messages = [Self.welcome]
    }

    /// Mensagens que vão para o modelo: últimas 6, sem a saudação nem erros.
    func history() -> [GuideWireMessage] {
        messages
            .filter { !$0.isWelcome && !$0.isError }
            .suffix(Self.historyLimit)
            .map { GuideWireMessage(role: $0.role == .user ? "user" : "assistant", content: $0.text) }
    }

    /// Agente da pergunta. Perguntas de continuação ("E amanhã?") caem em `.geral` no classificador local;
    /// nesse caso mantém o agente da conversa (o web resolve isso passando o histórico ao JEV).
    func agent(for question: String) -> GuideAgent {
        let classified = AgentRouter.classify(question)
        if classified == .geral, let lastAgent { return lastAgent }
        return classified
    }

    private func start(question: String) {
        isLoading = true
        task = Task { [weak self] in
            await self?.respond(to: question)
        }
    }

    private func respond(to question: String) async {
        let selected = agent(for: question)
        let contextText = await context.context(agent: selected, question: question)
        guard !Task.isCancelled else { return }

        let system = GuideWireMessage(role: "system", content: GuideSystemPrompt.text + "\n\n" + contextText)
        do {
            let answer = try await llm.complete(messages: [system] + history(), agent: selected)
            guard !Task.isCancelled else { return }
            lastAgent = selected
            messages.append(GuideMessage(role: .assistant, text: answer))
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            let message = (error as? GuideLLMError)?.userMessage ?? GuideLLMError.server("").userMessage
            messages.append(GuideMessage(role: .assistant, text: message, isError: true))
        }
        isLoading = false
    }
}
