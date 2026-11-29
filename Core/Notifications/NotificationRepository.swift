import Foundation
import Supabase

protocol NotificationRepository: Sendable {
    /// Junta as fontes do sino. Uma fonte que falha não derruba as outras: vai para `failedSources`.
    func fetch(userID: String, isAdmin: Bool, now: Date) async -> NotificationFetch
}

private struct MessageRow: Decodable {
    let id: String
    let senderID: String
    let createdAt: Date?
    let content: String

    enum CodingKeys: String, CodingKey { case id, content, senderID = "sender_id", createdAt = "created_at" }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.id), let sender = c.lenientString(.senderID) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "Mensagem incompleta")
        }
        self.id = id; senderID = sender
        createdAt = DateParsing.parse(c.lenientString(.createdAt))
        content = c.lenientString(.content) ?? ""
    }
}

private struct FriendRequestRow: Decodable {
    let id: String
    let senderID: String
    let createdAt: Date?

    enum CodingKeys: String, CodingKey { case id, senderID = "user_id", createdAt = "created_at" }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.id), let sender = c.lenientString(.senderID) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "Pedido incompleto")
        }
        self.id = id; senderID = sender
        createdAt = DateParsing.parse(c.lenientString(.createdAt))
    }
}

private struct ClaimRow: Decodable {
    let id: String
    let status: String?
    let createdAt: Date?
    let merchantName: String

    private struct Merchant: Decodable { let name: String? }
    enum CodingKeys: String, CodingKey { case id, status, merchants, createdAt = "created_at" }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.id) else { throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "Pedido sem id") }
        self.id = id
        status = c.lenientString(.status)
        createdAt = DateParsing.parse(c.lenientString(.createdAt))
        merchantName = (try? c.decodeIfPresent(Merchant.self, forKey: .merchants))?.name ?? "o comércio"
    }
}

struct SupabaseNotificationRepository: NotificationRepository {
    let client: SupabaseClient
    let salve: SalveRepository
    let moderation: ModerationRepository

    private struct Part<T> { var value: T?; var failed: String? }

    private static func capture<T>(_ label: String, _ work: @escaping () async throws -> T) async -> Part<T> {
        do { return Part(value: try await work(), failed: nil) } catch { return Part(value: nil, failed: label) }
    }

    func fetch(userID: String, isAdmin: Bool, now: Date) async -> NotificationFetch {
        let me = userID.lowercased()
        async let messages = Self.capture("Mensagens") { try await self.messages(me: me) }
        async let friends = Self.capture("Pedidos de amizade") { try await self.friendRequests(me: me) }
        async let invites = Self.capture("Rede S.O.S") { try await self.salve.contacts(userID: me) }
        async let alerts = Self.capture("Alertas") { try await self.salve.alerts() }
        async let promos = Self.capture("Promoções") { try await self.promotions() }
        async let claims = Self.capture("Reivindicações") { try await self.claims(me: me, isAdmin: isAdmin) }
        async let blockedIDs = (try? await self.moderation.blockedUserIDs(userID: me)) ?? []
        let (m, f, i, a, p, c, blocked) = await (messages, friends, invites, alerts, promos, claims, blockedIDs)

        var raw = RawNotificationSources()
        raw.messages = m.value ?? []
        raw.friendRequests = f.value ?? []
        raw.sosInvites = (i.value ?? []).filter { $0.isIncomingInvite(me: me) }
        raw.alerts = a.value ?? []
        raw.promos = p.value ?? []
        if isAdmin { raw.pendingClaims = c.value ?? [] } else { raw.myClaims = c.value ?? [] }

        let names = await SupabaseProfileNames(client: client).names(for: Array(raw.senderIDs))
        let items = NotificationBuilder.make(raw, names: names, blocked: blocked, me: me, now: now)
        let failed = [m.failed, f.failed, i.failed, a.failed, p.failed, c.failed].compactMap { $0 }
        return NotificationFetch(items: items, failedSources: failed)
    }

    // MARK: Fontes

    /// Últimas 5 mensagens recebidas em cada chat de anúncio (Delivery não tem `receiver_id`).
    private func messages(me: String) async throws -> [RawNotificationSources.Message] {
        let kinds: [(ListingKind, NotificationKind)] = [(.service, .serviceChat), (.ride, .rideChat), (.product, .productChat), (.rental, .rentalChat)]
        var result: [RawNotificationSources.Message] = []
        var failures = 0
        for (listing, kind) in kinds {
            do {
                let rows: [Lossy<MessageRow>] = try await client.from(listing.messagesTable)
                    .select("id, sender_id, created_at, content")
                    .eq("receiver_id", value: me)
                    .order("created_at", ascending: false).limit(5).execute().value
                result += rows.compactMap(\.value).map {
                    RawNotificationSources.Message(kind: kind, id: $0.id, senderID: $0.senderID, date: $0.createdAt, content: $0.content)
                }
            } catch { failures += 1 }
        }
        if failures == kinds.count { throw URLError(.badServerResponse) }
        return result
    }

    private func friendRequests(me: String) async throws -> [RawNotificationSources.FriendRequest] {
        let rows: [Lossy<FriendRequestRow>] = try await client.from("friends").select("id, user_id, created_at")
            .eq("friend_id", value: me).eq("status", value: "pending").execute().value
        return rows.compactMap(\.value).map { RawNotificationSources.FriendRequest(id: $0.id, senderID: $0.senderID, date: $0.createdAt) }
    }

    private func promotions() async throws -> [Promotion] {
        let rows: [Lossy<Promotion>] = try await client.from("merchant_promotions").select("*, merchants(name)")
            .in("status", values: ["active", "true"]).order("created_at", ascending: false).limit(3).execute().value
        return rows.compactMap(\.value)
    }

    /// Admin: pedidos pendentes. Demais: respostas aos meus pedidos.
    private func claims(me: String, isAdmin: Bool) async throws -> [RawNotificationSources.Claim] {
        let rows: [Lossy<ClaimRow>]
        if isAdmin {
            rows = try await client.from("merchant_claims").select("id, status, created_at, merchants(name)")
                .eq("status", value: "pending").order("created_at", ascending: false).limit(5).execute().value
        } else {
            rows = try await client.from("merchant_claims").select("id, status, created_at, merchants(name)")
                .eq("user_id", value: me).in("status", values: ["approved", "rejected"])
                .order("created_at", ascending: false).limit(5).execute().value
        }
        return rows.compactMap(\.value).map { RawNotificationSources.Claim(id: $0.id, status: $0.status, merchantName: $0.merchantName, date: $0.createdAt) }
    }
}
