import Foundation

/// Tipos de aviso do sino. Cada tipo existe no sino do web (`NotificationBell.jsx`) e tem tela no app nativo;
/// curtidas, comentários, seguidores e mensagens diretas ficam de fora porque o iOS ainda não tem essas telas.
enum NotificationKind: String, CaseIterable {
    case sosAlert, safetyAlert, sosRequest, friendRequest
    case serviceChat, rideChat, productChat, rentalChat
    case promo, adminClaim, claimApproved, claimRejected

    var isEmergency: Bool { self == .sosAlert || self == .sosRequest }

    var symbol: String {
        switch self {
        case .sosAlert: "light.beacon.max.fill"
        case .safetyAlert: "exclamationmark.triangle.fill"
        case .sosRequest: "shield.lefthalf.filled"
        case .friendRequest: "person.badge.plus"
        case .serviceChat: "wrench.and.screwdriver.fill"
        case .rideChat: "car.fill"
        case .productChat: "bag.fill"
        case .rentalChat: "house.fill"
        case .promo: "tag.fill"
        case .adminClaim: "building.2.fill"
        case .claimApproved: "checkmark.seal.fill"
        case .claimRejected: "xmark.seal.fill"
        }
    }

    /// Para onde o toque leva: aba do app e, no +iTA, a sub-aba (ids de `PremiumSection`).
    var destination: NotificationDestination {
        switch self {
        case .sosAlert, .safetyAlert, .sosRequest: NotificationDestination(tab: .premium, premiumSection: "salve")
        case .serviceChat: NotificationDestination(tab: .premium, premiumSection: "services")
        case .rideChat: NotificationDestination(tab: .premium, premiumSection: "rides")
        case .productChat: NotificationDestination(tab: .premium, premiumSection: "marketplace")
        case .rentalChat: NotificationDestination(tab: .premium, premiumSection: "rentals")
        case .promo: NotificationDestination(tab: .home, premiumSection: nil)
        case .friendRequest, .adminClaim, .claimApproved, .claimRejected: NotificationDestination(tab: .profile, premiumSection: nil)
        }
    }
}

struct NotificationDestination: Equatable {
    let tab: AppTab
    let premiumSection: String?
}

struct AppNotification: Identifiable, Equatable {
    let id: String
    let kind: NotificationKind
    /// `nil` quando o servidor não informa (convite S.O.S): o view model grava a primeira vez em que apareceu.
    var date: Date?
    let title: String
    let message: String
    let senderID: String?

    init(id: String, kind: NotificationKind, date: Date?, title: String, message: String, senderID: String? = nil) {
        self.id = id; self.kind = kind; self.date = date; self.title = title; self.message = message; self.senderID = senderID?.lowercased()
    }
}

struct NotificationFetch: Equatable {
    var items: [AppNotification] = []
    /// Fontes que falharam (ex.: "Mensagens"), para a tela avisar em vez de fingir que não há nada.
    var failedSources: [String] = []
}

enum NotificationRules {
    static let maxDismissed = 500

    static func visible(_ items: [AppNotification], dismissed: Set<String>) -> [AppNotification] {
        items.filter { !dismissed.contains($0.id) }
    }

    /// Não lidas = mais novas que a última abertura do painel (sem abertura ainda, todas são novas).
    static func isNew(_ item: AppNotification, lastSeen: Date?) -> Bool {
        guard let date = item.date else { return false }
        return lastSeen.map { date > $0 } ?? true
    }

    static func unreadCount(_ items: [AppNotification], lastSeen: Date?) -> Int {
        items.filter { isNew($0, lastSeen: lastSeen) }.count
    }

    static func badgeText(_ count: Int) -> String? {
        count <= 0 ? nil : (count > 9 ? "9+" : String(count))
    }

    /// Uma linha de prévia (sem quebras) com no máximo `limit` caracteres.
    static func preview(_ text: String, limit: Int = 90) -> String {
        let flat = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return flat.count > limit ? String(flat.prefix(limit - 1)) + "…" : flat
    }
}

/// O que cada tipo de fonte trouxe do servidor, antes de virar `AppNotification`.
struct RawNotificationSources {
    struct Message { let kind: NotificationKind; let id: String; let senderID: String; let date: Date?; let content: String }
    struct FriendRequest { let id: String; let senderID: String; let date: Date? }
    struct Claim { let id: String; let status: String?; let merchantName: String; let date: Date? }

    var messages: [Message] = []
    var friendRequests: [FriendRequest] = []
    var sosInvites: [SOSContact] = []
    var alerts: [SafetyAlert] = []
    var promos: [Promotion] = []
    var pendingClaims: [Claim] = []
    var myClaims: [Claim] = []

    /// Quem escreveu mensagens ou pediu amizade (nomes vêm de `profiles`).
    var senderIDs: Set<String> {
        Set(messages.map { $0.senderID.lowercased() } + friendRequests.map { $0.senderID.lowercased() })
    }

    init() {}
}

enum NotificationBuilder {
    /// Alertas de segurança somem do sino depois disso (igual à aba Salve!).
    static let alertLifetime: TimeInterval = 48 * 3600

    static func make(_ raw: RawNotificationSources, names: [String: String], blocked: Set<String>, me: String, now: Date) -> [AppNotification] {
        let blocked = Set(blocked.map { $0.lowercased() })
        let me = me.lowercased()
        func name(_ id: String) -> String { names[id.lowercased()] ?? "Alguém" }
        var items: [AppNotification] = []

        for m in raw.messages where !blocked.contains(m.senderID.lowercased()) {
            let prefix: String
            switch m.kind {
            case .serviceChat: prefix = "Orçamento"
            case .rideChat: prefix = "Carona"
            case .productChat: prefix = "Mercado"
            default: prefix = "BnB"
            }
            items.append(AppNotification(id: "chat-\(m.kind.rawValue)-\(m.id)", kind: m.kind, date: m.date,
                                         title: "\(prefix): \(name(m.senderID))", message: NotificationRules.preview(m.content),
                                         senderID: m.senderID))
        }

        for f in raw.friendRequests where !blocked.contains(f.senderID.lowercased()) {
            items.append(AppNotification(id: "friend-\(f.id)", kind: .friendRequest, date: f.date, title: "Pedido de amizade",
                                         message: "\(name(f.senderID)) quer ser seu amigo.", senderID: f.senderID))
        }

        for c in raw.sosInvites where !blocked.contains(c.contactID.lowercased()) {
            items.append(AppNotification(id: "sos-req-\(c.relationID)", kind: .sosRequest, date: nil, title: "Convite S.O.S",
                                         message: "\(c.name) quer entrar na sua rede de proteção.", senderID: c.contactID))
        }

        let limit = now.addingTimeInterval(-alertLifetime)
        for a in raw.alerts where a.userID != me && a.isVisible(to: me) && !blocked.contains(a.userID) && (a.createdAt.map { $0 >= limit } ?? true) {
            items.append(AppNotification(id: "alert-\(a.id)", kind: a.isSOS ? .sosAlert : .safetyAlert, date: a.createdAt,
                                         title: a.isSOS ? "EMERGÊNCIA S.O.S!" : "Alerta de segurança",
                                         message: a.isSOS ? "\(a.userName) precisa de ajuda agora." : "\(a.userName): \(a.title)",
                                         senderID: a.userID))
        }

        for p in raw.promos where !p.isExpired(at: now) {
            let text = p.title.isEmpty ? (p.description ?? "Nova promoção") : p.title
            items.append(AppNotification(id: "promo-\(p.id)", kind: .promo, date: p.createdAt, title: "Promoção / Aviso",
                                         message: NotificationRules.preview(p.merchantName.map { "\($0): \(text)" } ?? text)))
        }

        for c in raw.pendingClaims {
            items.append(AppNotification(id: "claim-admin-\(c.id)", kind: .adminClaim, date: c.date, title: "Nova solicitação",
                                         message: "Pedido para assumir \(c.merchantName)."))
        }

        for c in raw.myClaims {
            let approved = c.status == "approved"
            items.append(AppNotification(id: "claim-\(approved ? "ok" : "no")-\(c.id)", kind: approved ? .claimApproved : .claimRejected,
                                         date: c.date, title: approved ? "Reivindicação aprovada" : "Reivindicação recusada",
                                         message: approved ? "\(c.merchantName) agora é seu." : "Seu pedido sobre \(c.merchantName) foi recusado."))
        }
        return items
    }
}
