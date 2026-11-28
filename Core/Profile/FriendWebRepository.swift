import Foundation
import Supabase

protocol FriendWebLoading: Sendable {
    func web(for userID: String, me: FriendWebNode, blocked: Set<String>) async throws -> FriendWeb
}

struct SupabaseFriendWebRepository: FriendWebLoading {
    let client: SupabaseClient

    private struct EdgeRow: Decodable {
        let user_id: String?
        let friend_id: String?
        enum CodingKeys: String, CodingKey { case user_id, friend_id }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            user_id = c.lenientString(.user_id); friend_id = c.lenientString(.friend_id)
        }
    }

    private struct ProfileRow: Decodable {
        let id: String?
        let full_name: String?
        let avatar_url: String?
        let xp: Int?
        enum CodingKeys: String, CodingKey { case id, full_name, avatar_url, xp }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = c.lenientString(.id); full_name = c.lenientString(.full_name)
            avatar_url = c.lenientString(.avatar_url); xp = c.lenientInt(.xp)
        }
    }

    /// Só a rede do usuário: o web baixava TODAS as amizades do app; aqui busca apenas as dele e as que ligam amigos dele entre si.
    func web(for userID: String, me: FriendWebNode, blocked: Set<String>) async throws -> FriendWeb {
        let myID = userID.lowercased()
        let mine: [Lossy<EdgeRow>] = try await client.from("friends").select("user_id, friend_id")
            .eq("status", value: "accepted").or("user_id.eq.\(myID),friend_id.eq.\(myID)")
            .limit(200).execute().value
        var contactIDs: [String] = []
        for row in mine.compactMap(\.value) {
            guard let a = row.user_id?.lowercased(), let b = row.friend_id?.lowercased() else { continue }
            let other = a == myID ? b : a
            if other != myID, !blocked.contains(other), !contactIDs.contains(other) { contactIDs.append(other) }
        }
        contactIDs = Array(contactIDs.prefix(FriendWeb.maxNodes - 1))
        guard !contactIDs.isEmpty else { return FriendWeb(nodes: [me], edges: []) }

        let everyone = [myID] + contactIDs
        async let profiles: [Lossy<ProfileRow>] = client.from("profiles").select("id, full_name, avatar_url, xp")
            .in("id", values: everyone).execute().value
        async let between: [Lossy<EdgeRow>] = client.from("friends").select("user_id, friend_id")
            .eq("status", value: "accepted").in("user_id", values: contactIDs).in("friend_id", values: contactIDs)
            .limit(800).execute().value

        let byID = Dictionary(try await profiles.compactMap(\.value).compactMap { row in row.id.map { ($0.lowercased(), row) } },
                              uniquingKeysWith: { first, _ in first })
        var nodes = [me]
        for id in contactIDs {
            let row = byID[id]
            nodes.append(FriendWebNode(id: id, name: row?.full_name ?? "Morador",
                                       avatarURL: row?.avatar_url.flatMap(URL.init(string:)), xp: row?.xp ?? 0))
        }
        let raw = mine.compactMap(\.value).compactMap { r -> (String, String)? in
            guard let a = r.user_id, let b = r.friend_id else { return nil }
            return (a, b)
        } + (try await between).compactMap(\.value).compactMap { r -> (String, String)? in
            guard let a = r.user_id, let b = r.friend_id else { return nil }
            return (a, b)
        }
        return FriendWeb.make(nodes: nodes, rawEdges: raw)
    }
}
