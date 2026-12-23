import CoreLocation
import Foundation
import Observation

@MainActor
@Observable
final class LoyaltyViewModel {
    private(set) var state: ListState = .idle
    private(set) var cards: [LoyaltyCard] = []
    private(set) var notices: [LoyaltyNotice] = []
    private(set) var promotions: [String: [LoyaltyPromotion]] = [:]
    private(set) var code: LoyaltyCustomerCode?
    private(set) var codeError: String?
    private(set) var isJoining = false
    var visit: LoyaltyVisit?
    var notice: String?

    private let repository: LoyaltyRepository

    init(repository: LoyaltyRepository) { self.repository = repository }

    var unread: Int { notices.filter { !$0.isRead }.count }

    func load() async {
        if cards.isEmpty { state = .loading }
        do {
            cards = try await repository.cards()
            state = .loaded
        } catch { state = cards.isEmpty ? .failed : .loaded }
        if let value = try? await repository.notices() { notices = value }
    }

    /// Outra conta entrou: nada da anterior pode aparecer.
    func reset() {
        state = .idle; cards = []; notices = []; promotions = [:]; code = nil; codeError = nil; visit = nil
    }

    func renewCode() async {
        do {
            code = try await repository.customerCode()
            codeError = nil
        } catch is CancellationError {
        } catch {
            code = nil
            codeError = "Não foi possível gerar o seu QR."
        }
    }

    func loadPromotions(_ card: LoyaltyCard) async {
        guard promotions[card.id] == nil, let value = try? await repository.promotions(merchantID: card.id) else { return }
        promotions[card.id] = value
    }

    func markNoticesRead() async {
        let ids = notices.filter { !$0.isRead }.map(\.id)
        guard !ids.isEmpty, (try? await repository.markRead(ids: ids)) != nil else { return }
        notices = notices.map { item in var copy = item; copy.isRead = true; return copy }
    }

    func join(qr: String, location: CLLocation?) async {
        guard !isJoining else { return }
        guard case let .loyalty(merchantID, token)? = ScannedQR(qr) else {
            notice = "Este não é um QR de fidelidade do +iTACARÉ."
            return
        }
        guard let token else { notice = "QR desatualizado. Leia o QR do balcão do comércio."; return }
        isJoining = true
        defer { isJoining = false }
        var position: (lat: Double, lng: Double, accuracy: Double)?
        if let location, location.horizontalAccuracy >= 0 {
            position = (location.coordinate.latitude, location.coordinate.longitude, location.horizontalAccuracy)
        }
        do {
            visit = try await repository.join(merchantID: merchantID, token: token, position: position)
            promotions[merchantID] = nil
            await load()
        } catch {
            notice = ServerMessage.text(from: error) ?? "Não foi possível entrar agora. Tente de novo."
        }
    }

    func leave(_ card: LoyaltyCard) async {
        do {
            try await repository.leave(merchantID: card.id)
            cards.removeAll { $0.id == card.id }
            notice = "Você saiu do programa."
        } catch { notice = "Não foi possível sair do programa agora." }
    }
}
