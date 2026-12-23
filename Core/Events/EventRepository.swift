import Foundation
import Supabase

protocol EventRepository: Sendable {
    func events() async throws -> [AppEvent]
    func myTicket(eventID: String, userID: String) async throws -> EventTicket?
    func likeCount(eventID: String) async throws -> Int
    func followCount(eventID: String) async throws -> Int
    func isLiked(eventID: String, userID: String) async throws -> Bool
    func isFollowing(eventID: String, userID: String) async throws -> Bool
    func setLiked(_ liked: Bool, eventID: String, userID: String) async throws
    func setFollowing(_ following: Bool, eventID: String, userID: String) async throws
    /// Marca presença: usa o ingresso existente (se ainda não usado) ou cria um já usado. Devolve `nil` se já tinha feito check-in.
    func checkIn(eventID: String, userID: String) async throws -> EventTicket?
}

private struct EventSocialRow: Encodable { let event_id: String; let user_id: String }
private struct TicketInsert: Encodable { let event_id: String; let user_id: String; let price: Double; let status: String }
private struct TicketStatus: Encodable { let status: String }
private struct TicketRow: Decodable {
    let id: String
    let status: String?
    let price: Double?

    enum CodingKeys: String, CodingKey { case id, status, price }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.lenientString(.id) ?? ""
        status = c.lenientString(.status)
        price = c.lenientDouble(.price)
    }
    var ticket: EventTicket? { id.isEmpty ? nil : EventTicket(id: id, status: status ?? "paid", price: price ?? 0) }
}
private struct EventIDRow: Decodable { let event_id: String? }

struct SupabaseEventRepository: EventRepository {
    let client: SupabaseClient

    func events() async throws -> [AppEvent] {
        let rows: [Lossy<AppEvent>] = try await client.from("events").select().order("date", ascending: true).execute().value
        return rows.compactMap(\.value)
    }

    func myTicket(eventID: String, userID: String) async throws -> EventTicket? {
        let rows: [TicketRow] = try await client.from("tickets").select("id,status,price")
            .eq("event_id", value: eventID).eq("user_id", value: userID).neq("status", value: "cancelled")
            .order("created_at", ascending: true).limit(1).execute().value
        return rows.first?.ticket
    }

    func likeCount(eventID: String) async throws -> Int {
        try await client.from("event_likes").select("event_id", head: true, count: .exact).eq("event_id", value: eventID).execute().count ?? 0
    }

    func followCount(eventID: String) async throws -> Int {
        try await client.from("event_follows").select("event_id", head: true, count: .exact).eq("event_id", value: eventID).execute().count ?? 0
    }

    func isLiked(eventID: String, userID: String) async throws -> Bool {
        let rows: [EventIDRow] = try await client.from("event_likes").select("event_id")
            .eq("event_id", value: eventID).eq("user_id", value: userID).limit(1).execute().value
        return !rows.isEmpty
    }

    func isFollowing(eventID: String, userID: String) async throws -> Bool {
        let rows: [EventIDRow] = try await client.from("event_follows").select("event_id")
            .eq("event_id", value: eventID).eq("user_id", value: userID).limit(1).execute().value
        return !rows.isEmpty
    }

    func setLiked(_ liked: Bool, eventID: String, userID: String) async throws {
        try await toggle("event_likes", on: liked, eventID: eventID, userID: userID)
    }

    func setFollowing(_ following: Bool, eventID: String, userID: String) async throws {
        try await toggle("event_follows", on: following, eventID: eventID, userID: userID)
    }

    private func toggle(_ table: String, on: Bool, eventID: String, userID: String) async throws {
        if on {
            try await client.from(table).insert(EventSocialRow(event_id: eventID, user_id: userID)).execute()
        } else {
            try await client.from(table).delete().eq("event_id", value: eventID).eq("user_id", value: userID).execute()
        }
    }

    func checkIn(eventID: String, userID: String) async throws -> EventTicket? {
        if let existing = try await myTicket(eventID: eventID, userID: userID) {
            if existing.isUsed { return nil }
            let rows: [TicketRow] = try await client.from("tickets").update(TicketStatus(status: "used"))
                .eq("id", value: existing.id).neq("status", value: "used").select("id,status,price").execute().value
            return rows.first?.ticket   // vazio = alguém usou antes (corrida) → trata como já feito
        }
        let rows: [TicketRow] = try await client.from("tickets")
            .insert(TicketInsert(event_id: eventID, user_id: userID, price: 0, status: "used")).select("id,status,price").execute().value
        return rows.first?.ticket
    }
}
