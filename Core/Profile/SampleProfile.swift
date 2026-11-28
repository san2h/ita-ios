#if DEBUG
import Foundation

/// Dados fictícios do Painel para os prints do CI (só DEBUG).
struct SampleProfileRepository: ProfileRepository {
    static let userID = "11111111-2222-3333-4444-555555555555"

    func profile(userID: String) async throws -> UserProfile? { Self.profile }
    func transactions(userID: String) async throws -> [ItacoinTransaction] { Self.transactions }
    func socialStats(userID: String) async throws -> SocialStats { Self.stats }
    func pendingRequests(userID: String) async throws -> [FriendRequest] { Self.requests }
    func save(userID: String, edits: ProfileEdits) async throws {}
    func uploadAvatar(userID: String, jpeg: Data) async throws -> String { "" }
    func requestVerification(userID: String) async throws {}
    func setInviteCode(userID: String, code: String) async throws {}
    func respond(toRequest id: String, accept: Bool) async throws {}
    func connect(scannerID: String, ownerID: String) async throws -> NetworkingResult {
        NetworkingResult(success: true, message: "Conectados!")
    }

    static let profile = UserProfile(
        id: userID, fullName: "Marina Costa", bio: "Surfista e guia local. Amo Itacaré!", instagram: "@marina.surf",
        itacoins: 340, xp: 520, isVerified: true, userType: "premium_user", inviteCode: "marina+iTA")
    static let stats = SocialStats(friends: 12, followers: 48, following: 31)
    static let requests = [FriendRequest(id: "r1", senderID: "a", name: "Rafael Souza", avatarURL: nil)]
    static let transactions = [
        ItacoinTransaction(id: "1", amount: 50, type: "reward", description: "Check-in na Pizzaria Exemplo", createdAt: Date().addingTimeInterval(-3_600)),
        ItacoinTransaction(id: "2", amount: -20, type: "spend", description: "Resgate de cupom", createdAt: Date().addingTimeInterval(-86_400)),
        ItacoinTransaction(id: "3", amount: 50, type: "reward", description: "Conexão por QR", createdAt: Date().addingTimeInterval(-172_800)),
    ]
}

extension ProfileViewModel {
    /// Painel já carregado com dados fictícios.
    static func sample() -> ProfileViewModel {
        let model = ProfileViewModel(repository: SampleProfileRepository())
        model.apply(profile: SampleProfileRepository.profile, transactions: SampleProfileRepository.transactions,
                    stats: SampleProfileRepository.stats, requests: SampleProfileRepository.requests)
        return model
    }
}
#endif

#if DEBUG
extension FriendWebViewModel {
    private struct SampleLoader: FriendWebLoading {
        func web(for userID: String, me: FriendWebNode, blocked: Set<String>) async throws -> FriendWeb { .empty }
    }

    /// 18 pessoas em círculo com ligações fixas e dois nós escolhidos (para o print).
    static func sample() -> FriendWebViewModel {
        let names = ["Você", "Lucy", "Sarah", "Walt", "Megan", "Dennis", "Ryan", "Derek", "Laura", "Amy",
                     "Ashley", "Doug", "Emily", "Priya", "Nick", "Dan", "Rachel", "Beth"]
        let xps = [420, 80, 650, 1200, 90, 1700, 300, 760, 40, 150, 520, 910, 330, 1600, 20, 240, 880, 130]
        let nodes = names.enumerated().map { i, name in
            FriendWebNode(id: "n\(i)", name: name, avatarURL: nil, xp: xps[i], isMe: i == 0)
        }
        var raw: [(String, String)] = []
        for i in 0..<names.count {
            for j in (i + 1)..<names.count where (i * 7 + j * 3) % 5 < 2 || i == 0 && j % 2 == 1 {
                raw.append(("n\(i)", "n\(j)"))
            }
        }
        let web = FriendWeb.make(nodes: nodes, rawEdges: raw)
        return FriendWebViewModel(loader: SampleLoader(), preloaded: web, selection: ["n0", "n5"])
    }
}
#endif
