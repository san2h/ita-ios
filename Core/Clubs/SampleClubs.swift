#if DEBUG
import Foundation

/// Clubes fictícios para os prints do CI (só DEBUG).
struct SampleClubRepository: ClubRepository {
    static let me = "00000000-0000-0000-0000-000000000001"
    static let clubs: [Club] = [
        Club(id: "c1", name: "Surf Club Itacaré", description: "Quem vive o mar: dicas de pico, maré e swell.",
             category: "Esporte", isPaid: false, memberLimit: 200),
        Club(id: "c2", name: "Clube dos Chefs", description: "Jantares exclusivos e roteiros gastronômicos.",
             category: "Gastronomia", isPaid: true, price: 29.9, memberLimit: 40),
        Club(id: "c3", name: "Trilhas & Cachoeiras", description: "Saídas em grupo pela Mata Atlântica.",
             category: "Aventura", isPaid: false)
    ]
    private static func date(_ minutes: Int) -> Date { Date(timeIntervalSince1970: 1_785_000_000 + Double(minutes * 60)) }

    func clubs() async throws -> [Club] { Self.clubs }
    func myClubIDs(userID: String) async throws -> Set<String> { ["c1"] }
    func memberCount(clubID: String) async throws -> Int { 12 }
    func join(clubID: String, userID: String) async throws {}
    func messages(clubID: String) async throws -> [ClubMessage] {
        [ClubMessage(id: "m1", userID: "u2", content: "Pessoal, a Tiririca amanhã cedo vai estar boa!", createdAt: Self.date(0), authorName: "Marina"),
         ClubMessage(id: "m2", userID: Self.me, content: "Boa! Chego às 6h com a prancha.", createdAt: Self.date(3), authorName: "Você"),
         ClubMessage(id: "m3", userID: "u3", content: "Maré enchendo às 9h, vale esperar.", createdAt: Self.date(6), authorName: "Caio")]
    }
    func send(clubID: String, userID: String, content: String) async throws {}
    func members(clubID: String) async throws -> [ClubMember] {
        [ClubMember(userID: "u2", name: "Marina", joinedAt: Self.date(0)), ClubMember(userID: Self.me, name: "Você", joinedAt: Self.date(1)),
         ClubMember(userID: "u3", name: "Caio", joinedAt: Self.date(2))]
    }
    func photos(clubID: String) async throws -> [ClubPhoto] { [] }
    func uploadPhoto(clubID: String, userID: String, jpeg: Data) async throws {}
}

struct SampleModerationRepository: ModerationRepository {
    func blockedUserIDs(userID: String) async throws -> Set<String> { [] }
    func block(userID: String, blockedID: String) async throws {}
    func unblock(userID: String, blockedID: String) async throws {}
    func report(userID: String, target: ReportTarget, reason: ReportReason) async throws {}
}

struct SampleXPService: XPAwarding {
    func award(action: String, reference: String?) async -> XPAward { XPAward(awarded: false, amount: 0) }
}

extension ClubsViewModel {
    static func sample() -> ClubsViewModel {
        ClubsViewModel(repository: SampleClubRepository(), moderation: SampleModerationRepository(), xp: SampleXPService())
    }
}
#endif
