import Foundation
import Supabase

protocol AdminRepository: Sendable {
    func reports() async throws -> [AdminReport]
    func review(reportID: String, status: String) async throws
    func removeContent(reportID: String) async throws -> String
    func metrics() async throws -> AdminMetrics

    func saveEvent(_ draft: EventDraft, editingID: String?) async throws
    func deleteEvent(id: String) async throws

    func saveAtitude(kind: AtitudeKind, draft: AtitudeDraft, editingID: String?) async throws
    func pendingLeagueRequests(leagueID: String) async throws -> [LeagueRequest]
    func decideLeagueRequest(id: String, approve: Bool) async throws
    func startLeague(id: String) async throws
    func addPollOption(pollID: String, text: String) async throws
}

private struct ReportStatusUpdate: Encodable { let status: String; let resolved_at: String }
private struct RemoveParams: Encodable { let p_report_id: String }

private struct EventPayload: Encodable {
    let title: String
    let description: String
    let date: String
    let time: String?
    let location: String?
    let category: String
    let is_free: Bool
    let price: Double
    let reward_xp: Int
    let image_url: String?
}

private struct AtitudePayload: Encodable {
    let title: String
    let description: String
    let status: String
    let banner_url: String?
    let details: String?
    let prize: String?
    let category: String?
    let end_date: String?
    let goal_amount: Double?
    let raised_amount: Double?
}

private struct StatusUpdate: Encodable { let status: String }
private struct OptionInsert: Encodable { let poll_id: String; let text: String }
private struct RequestRow: Decodable {
    struct Profile: Decodable { let full_name: String? }
    let id: String
    let chess_username: String?
    let profiles: Profile?
    enum CodingKeys: String, CodingKey { case id, chess_username, profiles }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.lenientString(.id) ?? ""
        chess_username = c.lenientString(.chess_username)
        profiles = try? c.decodeIfPresent(Profile.self, forKey: .profiles)
    }
}

private func blankToNil(_ text: String) -> String? {
    let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
    return t.isEmpty ? nil : t
}

struct SupabaseAdminRepository: AdminRepository {
    let client: SupabaseClient

    func reports() async throws -> [AdminReport] {
        let rows: [Lossy<AdminReport>] = try await client.from("content_reports").select()
            .order("created_at", ascending: false).limit(200).execute().value
        let reports = rows.compactMap(\.value)
        let names = await SupabaseProfileNames(client: client).names(for: Array(Set(reports.flatMap { [$0.reportedID, $0.reporterID].compactMap { $0 } })))
        return reports.map { report in
            var copy = report
            copy.reportedName = report.reportedID.flatMap { names[$0] }
            copy.reporterName = report.reporterID.flatMap { names[$0] }
            return copy
        }
    }

    func review(reportID: String, status: String) async throws {
        try await client.from("content_reports")
            .update(ReportStatusUpdate(status: status, resolved_at: ISO8601DateFormatter().string(from: Date()))).eq("id", value: reportID).execute()
    }

    func removeContent(reportID: String) async throws -> String {
        try await client.rpc("admin_remove_reported_content", params: RemoveParams(p_report_id: reportID)).execute().value
    }

    func metrics() async throws -> AdminMetrics {
        try await client.rpc("admin_metrics").execute().value
    }

    func saveEvent(_ draft: EventDraft, editingID: String?) async throws {
        let payload = EventPayload(title: draft.title.trimmingCharacters(in: .whitespacesAndNewlines),
                                   description: draft.description.trimmingCharacters(in: .whitespacesAndNewlines),
                                   date: draft.dateText, time: blankToNil(draft.time), location: blankToNil(draft.location),
                                   category: draft.category, is_free: draft.isFree, price: draft.price, reward_xp: draft.rewardXP,
                                   image_url: blankToNil(draft.imageURL))
        if let editingID {
            try await client.from("events").update(payload).eq("id", value: editingID).execute()
        } else {
            try await client.from("events").insert(payload).execute()
        }
    }

    func deleteEvent(id: String) async throws {
        try await client.from("events").delete().eq("id", value: id).execute()
    }

    func saveAtitude(kind: AtitudeKind, draft: AtitudeDraft, editingID: String?) async throws {
        let payload = AtitudePayload(
            title: draft.title.trimmingCharacters(in: .whitespacesAndNewlines),
            description: draft.description.trimmingCharacters(in: .whitespacesAndNewlines),
            status: draft.status.isEmpty ? kind.defaultStatus : draft.status,
            banner_url: blankToNil(draft.bannerURL),
            details: kind == .ligas ? blankToNil(draft.details) : nil,
            prize: kind == .ligas ? (blankToNil(draft.prize) ?? "A definir") : nil,
            category: kind == .projetos ? blankToNil(draft.category) : nil,
            end_date: kind == .votacoes ? blankToNil(draft.endDateText) : nil,
            // Vaquinha é só divulgação: nenhum valor é arrecadado pelo app.
            goal_amount: kind == .vaquinhas && editingID == nil ? 0 : nil,
            raised_amount: kind == .vaquinhas && editingID == nil ? 0 : nil)
        if let editingID {
            try await client.from(kind.table).update(payload).eq("id", value: editingID).execute()
        } else {
            try await client.from(kind.table).insert(payload).execute()
        }
    }

    func pendingLeagueRequests(leagueID: String) async throws -> [LeagueRequest] {
        let rows: [RequestRow] = try await client.from("league_participants")
            .select("id, chess_username, profiles(full_name)").eq("league_id", value: leagueID).eq("status", value: "pending").execute().value
        return rows.filter { !$0.id.isEmpty }.map { LeagueRequest(id: $0.id, name: $0.profiles?.full_name ?? "Atleta", chessUsername: $0.chess_username) }
    }

    func decideLeagueRequest(id: String, approve: Bool) async throws {
        if approve {
            try await client.from("league_participants").update(StatusUpdate(status: "approved")).eq("id", value: id).execute()
        } else {
            try await client.from("league_participants").delete().eq("id", value: id).execute()
        }
    }

    func startLeague(id: String) async throws {
        try await client.from("leagues").update(StatusUpdate(status: "Em Andamento")).eq("id", value: id).execute()
    }

    func addPollOption(pollID: String, text: String) async throws {
        try await client.from("poll_options").insert(OptionInsert(poll_id: pollID, text: text)).execute()
    }
}
