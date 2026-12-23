import Foundation
import Supabase

/// Dados dos Clubes (`clubs`, `club_members`, `club_messages`, `club_photos`). Criar/editar clubes fica só na web.
protocol ClubRepository: Sendable {
    func clubs() async throws -> [Club]
    func myClubIDs(userID: String) async throws -> Set<String>
    func memberCount(clubID: String) async throws -> Int
    func join(clubID: String, userID: String) async throws
    func messages(clubID: String) async throws -> [ClubMessage]
    func send(clubID: String, userID: String, content: String) async throws
    func members(clubID: String) async throws -> [ClubMember]
    func photos(clubID: String) async throws -> [ClubPhoto]
    func uploadPhoto(clubID: String, userID: String, jpeg: Data) async throws
}

/// Denúncias e bloqueios (Guideline 1.2). Gravação só pelas funções do servidor compartilhadas com o Android
/// (`reportar_conteudo`, `bloquear_usuario`, `desbloquear_usuario`; ver `20261205140000_conta_moderacao.sql` no repo web).
protocol ModerationRepository: Sendable {
    func blockedUserIDs(userID: String) async throws -> Set<String>
    func block(userID: String, blockedID: String) async throws
    func unblock(userID: String, blockedID: String) async throws
    func report(userID: String, target: ReportTarget, reason: ReportReason) async throws
}

/// Pagamento de clubes pagos. Sem fluxo real, `isAvailable == false` e a entrada em clube pago fica bloqueada
/// (o web simula o pagamento com um `setTimeout` e deixa entrar de graça). Quando existir, injetar outro no `AppEnvironment`.
protocol ClubPaying: Sendable {
    var isAvailable: Bool { get }
    func pay(for club: Club) async throws
}

struct UnavailableClubPayer: ClubPaying {
    var isAvailable: Bool { false }
    func pay(for club: Club) async throws { throw ClubError.paymentUnavailable }
}

enum ClubError: Error, Equatable {
    case paymentUnavailable
    case clubFull
}

private struct ClubIDRow: Decodable {
    let clubID: String?
    enum CodingKeys: String, CodingKey { case clubID = "club_id" }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        clubID = c.lenientString(.clubID)
    }
}

private struct BlockedRow: Decodable {
    let blockedID: String?
    enum CodingKeys: String, CodingKey { case blockedID = "blocked_id" }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        blockedID = c.lenientString(.blockedID)
    }
}

private struct NewMember: Encodable {
    let club_id: String
    let user_id: String
    let role = "member"
}

private struct NewMessage: Encodable {
    let club_id: String
    let user_id: String
    let content: String
}

private struct NewPhoto: Encodable {
    let club_id: String
    let user_id: String
    let image_url: String
}

private struct ReportParams: Encodable {
    let p_tipo: String
    let p_alvo_id: String
    let p_alvo_user: String
    let p_motivo: String
}

private struct BlockParams: Encodable { let p_user: String }

struct SupabaseClubRepository: ClubRepository {
    let client: SupabaseClient

    func clubs() async throws -> [Club] {
        let rows: [Lossy<Club>] = try await client.from("clubs").select().order("name", ascending: true).execute().value
        return rows.compactMap(\.value)
    }

    func myClubIDs(userID: String) async throws -> Set<String> {
        let rows: [ClubIDRow] = try await client.from("club_members").select("club_id").eq("user_id", value: userID).execute().value
        return Set(rows.compactMap(\.clubID))
    }

    func memberCount(clubID: String) async throws -> Int {
        let rows: [ClubIDRow] = try await client.from("club_members").select("club_id").eq("club_id", value: clubID).execute().value
        return rows.count
    }

    func join(clubID: String, userID: String) async throws {
        try await client.from("club_members").insert(NewMember(club_id: clubID, user_id: userID)).execute()
    }

    func messages(clubID: String) async throws -> [ClubMessage] {
        // As 200 mais recentes, devolvidas em ordem cronológica.
        let rows: [Lossy<ClubMessage>] = try await client
            .from("club_messages")
            .select("*, profiles(full_name)")
            .eq("club_id", value: clubID)
            .order("created_at", ascending: false)
            .limit(200)
            .execute()
            .value
        return rows.compactMap(\.value).reversed()
    }

    func send(clubID: String, userID: String, content: String) async throws {
        try await client.from("club_messages").insert(NewMessage(club_id: clubID, user_id: userID, content: content)).execute()
    }

    func members(clubID: String) async throws -> [ClubMember] {
        let rows: [Lossy<ClubMember>] = try await client
            .from("club_members")
            .select("user_id, created_at, profiles(full_name, avatar_url)")
            .eq("club_id", value: clubID)
            .order("created_at", ascending: false)
            .execute()
            .value
        return rows.compactMap(\.value)
    }

    func photos(clubID: String) async throws -> [ClubPhoto] {
        let rows: [Lossy<ClubPhoto>] = try await client
            .from("club_photos")
            .select("id, user_id, image_url, created_at, profiles(full_name)")
            .eq("club_id", value: clubID)
            .order("created_at", ascending: false)
            .execute()
            .value
        return rows.compactMap(\.value)
    }

    func uploadPhoto(clubID: String, userID: String, jpeg: Data) async throws {
        let name = "\(Int(Date().timeIntervalSince1970 * 1000))-\(UUID().uuidString.prefix(8).lowercased()).jpg"
        let path = "club_gallery/\(clubID)/\(name)"
        _ = try await client.storage.from("images").upload(path, data: jpeg, options: FileOptions(contentType: "image/jpeg"))
        let url = AppConfig.supabaseURL
            .appendingPathComponent("storage/v1/object/public/images")
            .appendingPathComponent(path)
            .absoluteString
        try await client.from("club_photos").insert(NewPhoto(club_id: clubID, user_id: userID, image_url: url)).execute()
    }
}

struct SupabaseModerationRepository: ModerationRepository {
    let client: SupabaseClient

    func blockedUserIDs(userID: String) async throws -> Set<String> {
        let rows: [BlockedRow] = try await client.from("user_blocks").select("blocked_id").eq("blocker_id", value: userID).execute().value
        return Set(rows.compactMap { $0.blockedID?.lowercased() })
    }

    func block(userID: String, blockedID: String) async throws {
        try await client.rpc("bloquear_usuario", params: BlockParams(p_user: blockedID)).execute()
    }

    func unblock(userID: String, blockedID: String) async throws {
        try await client.rpc("desbloquear_usuario", params: BlockParams(p_user: blockedID)).execute()
    }

    func report(userID: String, target: ReportTarget, reason: ReportReason) async throws {
        try await client.rpc("reportar_conteudo", params: ReportParams(
            p_tipo: target.type, p_alvo_id: target.contentID, p_alvo_user: target.reportedUserID, p_motivo: reason.code)).execute()
    }
}
