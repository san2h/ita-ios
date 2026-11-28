import Foundation

struct GuideWireMessage: Codable, Equatable {
    let role: String
    let content: String
}

enum GuideLLMError: Error, Equatable {
    case offline
    case timeout
    case server(String)
    case emptyResponse

    /// Mensagem mostrada ao usuário (texto igual ao espírito do web).
    var userMessage: String {
        switch self {
        case .offline: "Sem conexão com a internet. Verifique a rede e tente de novo."
        case .timeout: "O Guia IA demorou para responder. Tente novamente em instantes."
        case .server, .emptyResponse: "Não consegui responder agora. Tente novamente em instantes."
        }
    }
}

/// Chama a Edge Function `llm-chat` (o servidor escolhe o modelo: Gemini → Groq → NVIDIA).
protocol GuideLLMServicing: Sendable {
    func complete(messages: [GuideWireMessage], agent: GuideAgent) async throws -> String
}

struct SupabaseGuideLLMService: GuideLLMServicing {
    static let timeout: TimeInterval = 40
    var session: URLSession = .shared
    var endpoint = AppConfig.supabaseURL.appendingPathComponent("functions/v1/llm-chat")

    private struct Body: Encodable {
        let messages: [GuideWireMessage]
        let agent: String
    }

    private struct Reply: Decodable {
        let content: String?
        let error: String?
    }

    func complete(messages: [GuideWireMessage], agent: GuideAgent) async throws -> String {
        var request = URLRequest(url: endpoint, timeoutInterval: Self.timeout)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(AppConfig.supabaseAnonKey)", forHTTPHeaderField: "Authorization")
        request.setValue(AppConfig.supabaseAnonKey, forHTTPHeaderField: "apikey")
        request.httpBody = try JSONEncoder().encode(Body(messages: messages, agent: agent.rawValue))

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError where error.code == .timedOut {
            throw GuideLLMError.timeout
        } catch let error as URLError where [.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed].contains(error.code) {
            throw GuideLLMError.offline
        }

        let reply = try? JSONDecoder().decode(Reply.self, from: data)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw GuideLLMError.server(reply?.error ?? "HTTP \(status)")
        }
        guard let content = reply?.content?.trimmingCharacters(in: .whitespacesAndNewlines), !content.isEmpty else {
            throw GuideLLMError.emptyResponse
        }
        return content
    }
}
