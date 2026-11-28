import Foundation
import Supabase

/// Dados do Painel/Perfil (tabelas `profiles`, `itacoin_transactions`, `friends`, `follows`).
protocol ProfileRepository: Sendable {
    func profile(userID: String) async throws -> UserProfile?
    func transactions(userID: String) async throws -> [ItacoinTransaction]
    func socialStats(userID: String) async throws -> SocialStats
    func pendingRequests(userID: String) async throws -> [FriendRequest]
    func save(userID: String, edits: ProfileEdits) async throws
    /// Envia a foto e grava `avatar_url`; devolve a URL pública.
    func uploadAvatar(userID: String, jpeg: Data) async throws -> String
    func requestVerification(userID: String) async throws
    func setInviteCode(userID: String, code: String) async throws
    func respond(toRequest id: String, accept: Bool) async throws
    /// QR de um amigo: RPC `accept_qr_networking` (cria a conexão e dá XP no servidor).
    func connect(scannerID: String, ownerID: String) async throws -> NetworkingResult
}

private struct EmptyRow: Decodable {}

private struct FriendRow: Decodable {
    let id: String
    let senderID: String

    enum CodingKeys: String, CodingKey { case id; case senderID = "user_id" }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.id), let sender = c.lenientString(.senderID) else {
            throw DecodingError.keyNotFound(CodingKeys.id, .init(codingPath: decoder.codingPath, debugDescription: "linha inválida"))
        }
        self.id = id
        senderID = sender
    }
}

private struct PublicProfileRow: Decodable {
    let id: String
    let fullName: String?
    let avatarURL: String?

    enum CodingKeys: String, CodingKey { case id; case fullName = "full_name"; case avatarURL = "avatar_url" }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.lenientString(.id) ?? ""
        fullName = c.lenientString(.fullName)
        avatarURL = c.lenientString(.avatarURL)
    }
}

private struct NetworkingParams: Encodable {
    let p_scanner_id: String
    let p_owner_id: String
}

struct SupabaseProfileRepository: ProfileRepository {
    let client: SupabaseClient

    func profile(userID: String) async throws -> UserProfile? {
        let rows: [UserProfile] = try await client
            .from("profiles")
            .select()
            .eq("id", value: userID)
            .limit(1)
            .execute()
            .value
        return rows.first
    }

    func transactions(userID: String) async throws -> [ItacoinTransaction] {
        let rows: [Lossy<ItacoinTransaction>] = try await client
            .from("itacoin_transactions")
            .select()
            .eq("user_id", value: userID)
            .order("created_at", ascending: false)
            .limit(20)
            .execute()
            .value
        return rows.compactMap(\.value)
    }

    func socialStats(userID: String) async throws -> SocialStats {
        async let friends: [EmptyRow] = client
            .from("friends").select("id")
            .eq("status", value: "accepted")
            .or("user_id.eq.\(userID),friend_id.eq.\(userID)")
            .execute().value
        async let followers: [EmptyRow] = client
            .from("follows").select("follower_id")
            .eq("following_id", value: userID)
            .execute().value
        async let following: [EmptyRow] = client
            .from("follows").select("following_id")
            .eq("follower_id", value: userID)
            .execute().value
        return try await SocialStats(friends: friends.count, followers: followers.count, following: following.count)
    }

    func pendingRequests(userID: String) async throws -> [FriendRequest] {
        let rows: [Lossy<FriendRow>] = try await client
            .from("friends")
            .select()
            .eq("friend_id", value: userID)
            .eq("status", value: "pending")
            .execute()
            .value
        let requests = rows.compactMap(\.value)
        guard !requests.isEmpty else { return [] }
        let profiles: [Lossy<PublicProfileRow>] = try await client
            .from("profiles")
            .select("id, full_name, avatar_url")
            .in("id", values: requests.map(\.senderID))
            .execute()
            .value
        let byID = Dictionary(profiles.compactMap(\.value).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return requests.map { request in
            let sender = byID[request.senderID]
            return FriendRequest(id: request.id, senderID: request.senderID,
                                 name: sender?.fullName ?? "Usuário", avatarURL: sender?.avatarURL)
        }
    }

    func save(userID: String, edits: ProfileEdits) async throws {
        let clean = edits.trimmed
        // Mantém o nome também nos metadados da conta, como o web faz.
        _ = try? await client.auth.update(user: UserAttributes(data: ["full_name": .string(clean.fullName)]))
        try await client.from("profiles").update(clean).eq("id", value: userID).execute()
    }

    func uploadAvatar(userID: String, jpeg: Data) async throws -> String {
        let path = "avatars/\(userID)-\(Int(Date().timeIntervalSince1970 * 1000)).jpg"
        _ = try await client.storage.from("images")
            .upload(path, data: jpeg, options: FileOptions(contentType: "image/jpeg"))
        let publicURL = AppConfig.supabaseURL
            .appendingPathComponent("storage/v1/object/public/images")
            .appendingPathComponent(path)
            .absoluteString
        _ = try? await client.auth.update(user: UserAttributes(data: ["avatar_url": .string(publicURL)]))
        try await client.from("profiles").update(["avatar_url": publicURL]).eq("id", value: userID).execute()
        return publicURL
    }

    func requestVerification(userID: String) async throws {
        try await client.from("profiles").update(["verification_requested": true]).eq("id", value: userID).execute()
    }

    func setInviteCode(userID: String, code: String) async throws {
        try await client.from("profiles").update(["invite_code": code]).eq("id", value: userID).execute()
    }

    func respond(toRequest id: String, accept: Bool) async throws {
        if accept {
            try await client.from("friends").update(["status": "accepted"]).eq("id", value: id).execute()
        } else {
            try await client.from("friends").delete().eq("id", value: id).execute()
        }
    }

    func connect(scannerID: String, ownerID: String) async throws -> NetworkingResult {
        try await client
            .rpc("accept_qr_networking", params: NetworkingParams(p_scanner_id: scannerID, p_owner_id: ownerID))
            .execute()
            .value
    }
}
