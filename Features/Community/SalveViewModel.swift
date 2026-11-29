import Foundation
import Observation

@MainActor
@Observable
final class SalveViewModel {
    private(set) var state: ListState = .idle
    private(set) var contacts: [SOSContact] = []
    private(set) var allAlerts: [SafetyAlert] = []
    private(set) var isSending = false
    /// Causa da última falha de carregamento (rede S.O.S e/ou alertas); `nil` quando tudo carregou.
    private(set) var errorDetail: String?
    var notice: String?

    /// Alertas mais antigos que isso saem da lista (no web ficam "ativos" para sempre até alguém encerrar).
    static let alertLifetime: TimeInterval = 48 * 3600

    let repository: SalveRepository
    let xp: XPAwarding
    let moderation: CommunityModeration
    private let now: () -> Date

    init(repository: SalveRepository, xp: XPAwarding, moderation: CommunityModeration, now: @escaping () -> Date = Date.init) {
        self.repository = repository; self.xp = xp; self.moderation = moderation; self.now = now
    }

    /// Minha rede S.O.S (aceitos) e convites pendentes de quem não bloqueei.
    var network: [SOSContact] { contacts.filter { !moderation.isBlocked($0.contactID) } }
    var acceptedContacts: [SOSContact] { network.filter { $0.status == .accepted } }

    func alerts(for userID: String) -> [SafetyAlert] {
        let limit = now().addingTimeInterval(-Self.alertLifetime)
        return allAlerts.filter { alert in
            alert.isVisible(to: userID) && !moderation.isBlocked(alert.userID) && (alert.createdAt.map { $0 >= limit } ?? true)
        }
    }

    private static func capture<T>(_ work: @escaping () async throws -> T) async -> Result<T, Error> {
        do { return .success(try await work()) } catch { return .failure(error) }
    }

    func load(userID: String) async {
        if contacts.isEmpty && allAlerts.isEmpty { state = .loading }
        await moderation.load(userID: userID)
        async let people = Self.capture { try await self.repository.contacts(userID: userID) }
        async let list = Self.capture { try await self.repository.alerts() }
        let (peopleResult, listResult) = await (people, list)
        let loadedContacts = try? peopleResult.get()
        let loadedAlerts = try? listResult.get()
        if let loadedContacts { contacts = loadedContacts }
        if let loadedAlerts { allAlerts = loadedAlerts }
        var failures: [String] = []
        if case let .failure(error) = peopleResult { failures.append("Rede S.O.S: " + ErrorDetail.text(error)) }
        if case let .failure(error) = listResult { failures.append("Alertas: " + ErrorDetail.text(error)) }
        errorDetail = failures.isEmpty ? nil : failures.joined(separator: "\n")
        state = (loadedContacts == nil && loadedAlerts == nil && contacts.isEmpty && allAlerts.isEmpty) ? .failed : .loaded
    }

    // MARK: Rede

    /// Convidar, aceitar, cancelar ou remover, conforme o estado atual (a confirmação de cancelar/remover é da tela).
    func toggle(_ contact: SOSContact, userID: String) async {
        let me = userID.lowercased()
        do {
            switch contact.status {
            case .none:
                try await repository.setStatus(.pending, senderID: me, userID: me, contactID: contact.contactID)
                notice = "Convite S.O.S enviado! Aguardando o amigo aceitar."
                _ = await xp.award(action: "SEND_SOS_INVITE", reference: "invite_\(contact.relationID)")
            case .pending where contact.isIncomingInvite(me: me):
                try await repository.setStatus(.accepted, senderID: nil, userID: me, contactID: contact.contactID)
                notice = "Pessoa adicionada à sua rede S.O.S!"
                _ = await xp.award(action: "ACCEPT_SOS", reference: "accept_\(contact.relationID)")
            case .pending, .accepted:
                try await repository.setStatus(.none, senderID: nil, userID: me, contactID: contact.contactID)
            }
        } catch {
            notice = "Não foi possível atualizar a rede."
        }
        await load(userID: userID)
    }

    // MARK: Alertas

    /// Cria o alerta. Contatos escolhidos (ou toda a rede, no crítico) ficam em `notified_users`.
    @discardableResult
    func send(level: SOSLevel, description: String, notify: [String], latitude: Double?, longitude: Double?,
              userID: String, userName: String) async -> Bool {
        let text = description.trimmed
        let recipients = level == .critical ? acceptedContacts.map(\.contactID) : notify
        if level != .critical && text.isEmpty { notice = "Descreva o que aconteceu."; return false }
        if level != .critical && recipients.isEmpty { notice = "Escolha pelo menos um contato."; return false }
        guard !isSending else { return false }
        isSending = true
        defer { isSending = false }
        do {
            try await repository.create(
                level: level, description: level == .critical ? "Usuário em perigo imediato." : text,
                latitude: latitude, longitude: longitude, user: (userID.lowercased(), userName), notified: recipients)
            await load(userID: userID)
            return true
        } catch {
            notice = "Não foi possível enviar o alerta. Se for urgente, ligue 190 ou 192."
            return false
        }
    }

    func resolve(_ alert: SafetyAlert, userID: String) async {
        guard alert.userID == userID.lowercased() else { return }
        do {
            try await repository.resolve(alertID: alert.id)
            await load(userID: userID)
        } catch {
            notice = "Não foi possível encerrar o alerta."
        }
    }
}
