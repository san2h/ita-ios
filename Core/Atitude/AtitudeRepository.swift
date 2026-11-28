import Foundation
import Supabase

protocol AtitudeRepository: Sendable {
    func items(_ kind: AtitudeKind) async throws -> [AtitudeItem]
    func photos(kind: AtitudeKind, itemID: String) async throws -> [URL]
    func pollTally(pollID: String) async throws -> PollTally
    func vote(pollID: String, optionID: String, userID: String) async throws
    func leagueRanking(leagueID: String) async throws -> [LeagueAthlete]
    func leagueMembership(leagueID: String, userID: String) async throws -> LeagueMembership
    func requestToJoin(leagueID: String, userID: String, chessUsername: String) async throws
}

private struct PhotoRow: Decodable { let image_url: String? }
private struct OptionRow: Decodable {
    let id: String?
    let text: String?
    enum CodingKeys: String, CodingKey { case id, text }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.lenientString(.id); text = c.lenientString(.text)
    }
}
private struct VoteRow: Decodable {
    let option_id: String?
    let user_id: String?
    enum CodingKeys: String, CodingKey { case option_id, user_id }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        option_id = c.lenientString(.option_id); user_id = c.lenientString(.user_id)
    }
}
private struct VoteInsert: Encodable { let poll_id: String; let option_id: String; let user_id: String }
private struct JoinInsert: Encodable { let league_id: String; let user_id: String; let chess_username: String; let status: String }
private struct ProfileLite: Decodable {
    let full_name: String?
    let avatar_url: String?
}
private struct AthleteRow: Decodable {
    let id: String
    let user_id: String?
    let chess_username: String?
    let points: Int?
    let wins: Int?
    let losses: Int?
    let profiles: ProfileLite?

    enum CodingKeys: String, CodingKey { case id, user_id, chess_username, points, wins, losses, profiles }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.lenientString(.id) ?? ""
        user_id = c.lenientString(.user_id)
        chess_username = c.lenientString(.chess_username)
        points = c.lenientInt(.points); wins = c.lenientInt(.wins); losses = c.lenientInt(.losses)
        profiles = try? c.decodeIfPresent(ProfileLite.self, forKey: .profiles)
    }
}
private struct StatusRow: Decodable { let status: String? }

struct SupabaseAtitudeRepository: AtitudeRepository {
    let client: SupabaseClient

    func items(_ kind: AtitudeKind) async throws -> [AtitudeItem] {
        let rows: [Lossy<AtitudeItem>] = try await client.from(kind.table).select().order("created_at", ascending: false).execute().value
        return rows.compactMap(\.value)
    }

    func photos(kind: AtitudeKind, itemID: String) async throws -> [URL] {
        let rows: [PhotoRow] = try await client.from(kind.photoTable).select("image_url")
            .eq(kind.photoForeignKey, value: itemID).order("created_at", ascending: false).execute().value
        return rows.compactMap { $0.image_url.flatMap { URL(string: $0) } }
    }

    func pollTally(pollID: String) async throws -> PollTally {
        let options: [OptionRow] = try await client.from("poll_options").select("id,text").eq("poll_id", value: pollID)
            .order("created_at", ascending: true).execute().value
        let votes: [VoteRow] = try await client.from("poll_votes").select("option_id,user_id").eq("poll_id", value: pollID).execute().value
        return PollTally(
            options: options.compactMap { o in o.id.flatMap { id in o.text.map { PollOption(id: id, text: $0) } } },
            votes: votes.compactMap { v in v.option_id.flatMap { o in v.user_id.map { PollVote(optionID: o, userID: $0) } } })
    }

    func vote(pollID: String, optionID: String, userID: String) async throws {
        try await client.from("poll_votes").insert(VoteInsert(poll_id: pollID, option_id: optionID, user_id: userID)).execute()
    }

    func leagueRanking(leagueID: String) async throws -> [LeagueAthlete] {
        let rows: [AthleteRow] = try await client.from("league_participants")
            .select("id, user_id, chess_username, points, wins, losses, profiles(full_name, avatar_url)")
            .eq("league_id", value: leagueID).eq("status", value: "approved").order("points", ascending: false).execute().value
        return rows.compactMap { r in
            guard let uid = r.user_id, !r.id.isEmpty else { return nil }
            return LeagueAthlete(id: r.id, userID: uid, name: r.profiles?.full_name ?? "Atleta", chessUsername: r.chess_username,
                                 points: r.points ?? 0, wins: r.wins ?? 0, losses: r.losses ?? 0,
                                 avatarURL: r.profiles?.avatar_url.flatMap { URL(string: $0) })
        }
    }

    func leagueMembership(leagueID: String, userID: String) async throws -> LeagueMembership {
        let rows: [StatusRow] = try await client.from("league_participants").select("status")
            .eq("league_id", value: leagueID).eq("user_id", value: userID).limit(1).execute().value
        guard let status = rows.first?.status else { return .none }
        return status == "approved" ? .approved : .pending
    }

    func requestToJoin(leagueID: String, userID: String, chessUsername: String) async throws {
        try await client.from("league_participants")
            .insert(JoinInsert(league_id: leagueID, user_id: userID, chess_username: chessUsername, status: "pending")).execute()
    }
}
