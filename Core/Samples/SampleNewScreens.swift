#if DEBUG
import Foundation

/// Dados fictícios (só DEBUG) para os prints de Eventos, Quiz, Atitude Positiva e Admin.
@MainActor
enum SampleNewScreens {
    /// Sábado, 28/11/2026, 14h (fuso de Itacaré).
    static let now: Date = EventCalendar.date(from: "2026-11-28")!.addingTimeInterval(3600 * 14)

    static let events: [AppEvent] = [
        AppEvent(id: "e1", title: "Feira do Cacau na Praça", description: "Chocolate artesanal, música ao vivo e comidas típicas com produtores da região.",
                 dateText: "2026-11-28", time: "16:00", location: "Praça Santos Dumont", category: "feira", isFree: true, rewardXP: 50),
        AppEvent(id: "e2", title: "Show na Tiririca", description: "Banda local ao pôr do sol.", dateText: "2026-11-29", time: "18:30",
                 location: "Praia da Tiririca", category: "show", isFree: false, price: 40),
        AppEvent(id: "e3", title: "Workshop de surf para iniciantes", dateText: "2026-12-05", time: "08:00", location: "Praia da Concha",
                 category: "workshop", isFree: false, price: 120.5),
    ]

    struct EventRepo: EventRepository {
        func events() async throws -> [AppEvent] { SampleNewScreens.events }
        func myTicket(eventID: String, userID: String) async throws -> EventTicket? { nil }
        func likeCount(eventID: String) async throws -> Int { 12 }
        func followCount(eventID: String) async throws -> Int { 7 }
        func isLiked(eventID: String, userID: String) async throws -> Bool { true }
        func isFollowing(eventID: String, userID: String) async throws -> Bool { false }
        func setLiked(_ liked: Bool, eventID: String, userID: String) async throws {}
        func setFollowing(_ following: Bool, eventID: String, userID: String) async throws {}
        func checkIn(eventID: String, userID: String) async throws -> EventTicket? { nil }
    }

    static var eventsModel: EventsViewModel { EventsViewModel(repository: EventRepo(), xp: SampleXPService(), now: { now }) }

    static var eventDetailModel: EventDetailViewModel {
        EventDetailViewModel(event: events[0], userID: "u", repository: EventRepo(), xp: SampleXPService(), now: { now })
    }

    // MARK: Atitude Positiva

    static let atitudeItems: [AtitudeKind: [AtitudeItem]] = [
        .ligas: [AtitudeItem(id: "l1", title: "Liga de Xadrez Itacaré", description: "Torneio mensal entre moradores.", status: "Inscrições Abertas",
                             details: "Formato: Mata-Mata • Vagas: 16", prize: "Troféu e camiseta")],
        .projetos: [AtitudeItem(id: "p1", title: "Mutirão de limpeza da Tiririca", description: "Todo primeiro sábado do mês.", status: "Ativo", category: "Meio Ambiente")],
        .votacoes: [AtitudeItem(id: "v1", title: "Qual espaço merece uma praça nova?", description: "Consulta pública da comunidade.", status: "Aberta", endDateText: "2026-12-15")],
        .vaquinhas: [AtitudeItem(id: "q1", title: "Projeto Tartarugas Marinhas", description: "Divulgação da ONG local. Para ajudar, fale com a organização pelo Instagram @tartarugasita.", status: "Arrecadando")],
        .campanhas: [AtitudeItem(id: "c1", title: "Praia limpa, vida longa", description: "Leve seu lixo de volta.", status: "Ativo")],
    ]

    struct AtitudeRepo: AtitudeRepository {
        func items(_ kind: AtitudeKind) async throws -> [AtitudeItem] { SampleNewScreens.atitudeItems[kind] ?? [] }
        func photos(kind: AtitudeKind, itemID: String) async throws -> [URL] { [] }
        func pollTally(pollID: String) async throws -> PollTally {
            let options = [PollOption(id: "a", text: "Largo da Concha"), PollOption(id: "b", text: "Beira do rio"), PollOption(id: "c", text: "Entrada da cidade")]
            let votes = (0..<9).map { PollVote(optionID: "a", userID: "x\($0)") } + (0..<5).map { PollVote(optionID: "b", userID: "y\($0)") }
                + [PollVote(optionID: "c", userID: "z")]
            return PollTally(options: options, votes: votes)
        }
        func vote(pollID: String, optionID: String, userID: String) async throws {}
        func leagueRanking(leagueID: String) async throws -> [LeagueAthlete] {
            [LeagueAthlete(id: "1", userID: "a", name: "Marina", chessUsername: "marina_i", points: 12, wins: 4, losses: 1, avatarURL: nil),
             LeagueAthlete(id: "2", userID: "b", name: "Beto", chessUsername: "beto88", points: 9, wins: 3, losses: 2, avatarURL: nil)]
        }
        func leagueMembership(leagueID: String, userID: String) async throws -> LeagueMembership { .none }
        func requestToJoin(leagueID: String, userID: String, chessUsername: String) async throws {}
    }

    static var atitudeModel: AtitudeViewModel { AtitudeViewModel(repository: AtitudeRepo()) }

    static var pollDetailModel: AtitudeDetailViewModel {
        AtitudeDetailViewModel(kind: .votacoes, item: atitudeItems[.votacoes]![0], userID: "me", repository: AtitudeRepo(), now: { now })
    }

    static var leagueDetailModel: AtitudeDetailViewModel {
        AtitudeDetailViewModel(kind: .ligas, item: atitudeItems[.ligas]![0], userID: "me", repository: AtitudeRepo(), now: { now })
    }

    // MARK: Admin

    struct AdminRepo: AdminRepository {
        func reports() async throws -> [AdminReport] {
            [AdminReport(id: "r1", createdAt: now.addingTimeInterval(-3600), contentType: "product_message", reason: "spam", reportedName: "Carlos", reporterName: "Ana"),
             AdminReport(id: "r2", createdAt: now.addingTimeInterval(-86400), contentType: "user", reason: "assedio", reportedName: "Joel"),
             AdminReport(id: "r3", createdAt: now.addingTimeInterval(-172800), contentType: "club_photo", reason: "sexual", status: "resolved")]
        }
        func review(reportID: String, status: String) async throws {}
        func removeContent(reportID: String) async throws -> String { "conteúdo removido" }
        func metrics() async throws -> AdminMetrics { AdminMetrics(users: 1280, merchants: 214, checkins30d: 540, upcomingEvents: 6, openReports: 2) }
        func saveEvent(_ draft: EventDraft, editingID: String?) async throws {}
        func deleteEvent(id: String) async throws {}
        func saveAtitude(kind: AtitudeKind, draft: AtitudeDraft, editingID: String?) async throws {}
        func pendingLeagueRequests(leagueID: String) async throws -> [LeagueRequest] { [] }
        func decideLeagueRequest(id: String, approve: Bool) async throws {}
        func startLeague(id: String) async throws {}
        func addPollOption(pollID: String, text: String) async throws {}
    }

    struct AdminContentRepo: AdminContentRepository {
        func places() async throws -> [AdminPlace] {
            [AdminPlace(id: "m1", name: "Restaurante Mar Aberto", category: "restaurantes", isPartner: true),
             AdminPlace(id: "m2", name: "Praia da Tiririca", category: "praias"),
             AdminPlace(id: "m3", name: "Pousada Tororomba", category: "hospedagem")]
        }
        func savePlace(_ draft: PlaceDraft, editingID: String?) async throws {}
        func qrToken(_ kind: AdminQR.Kind, merchantID: String, renew: Bool) async throws -> String { "exemplo0exemplo0exemplo0" }
        func claims() async throws -> [AdminClaim] {
            [AdminClaim(id: "c1", notes: "Sou o dono, tenho CNPJ.", createdAt: now.addingTimeInterval(-7200), merchantName: "Restaurante Mar Aberto", category: "restaurantes"),
             AdminClaim(id: "c2", merchantName: "Pousada Tororomba", category: "hospedagem")]
        }
        func decideClaim(id: String, approve: Bool) async throws {}
        func promotions() async throws -> [AdminPromotion] { [AdminPromotion(id: "p1", title: "Happy hour 2x1", status: "active", clicks: 37)] }
        func createPromotion(_ draft: PromotionNoticeDraft) async throws {}
        func updatePromotion(_ promotion: AdminPromotion) async throws {}
        func deletePromotion(id: String) async throws {}
        func clubs() async throws -> [Club] { [Club(id: "k1", name: "Surf Itacaré", category: "Esporte")] }
        func saveClub(_ draft: ClubDraft, editingID: String?) async throws {}
        func deleteClub(id: String) async throws {}
    }

    struct AdminBusinessRepo: AdminBusinessRepository {
        private let base = Date(timeIntervalSince1970: 1_795_000_000)
        func receipts() async throws -> [FinancialReceipt] {
            [FinancialReceipt(id: "n1", createdAt: base, merchantName: "Mercado Beira Mar", totalValue: 148.90),
             FinancialReceipt(id: "n2", createdAt: base.addingTimeInterval(-86_400), merchantName: "Padaria do Porto", totalValue: 36.5),
             FinancialReceipt(id: "n3", createdAt: base.addingTimeInterval(-172_800), merchantName: "Posto Itacaré", totalValue: 210)]
        }
        func saveReceipt(merchantName: String, total: Double, rawText: String, jpeg: Data?) async throws {}
        func fidelityReport(merchantID: String, days: Int) async throws -> FidelityReport {
            var r = FidelityReport()
            r.members = 48; r.newMembers = 12; r.visits = 131; r.returning = 29; r.returnRate = 60.4; r.redeemed = 7
            for (hour, n) in [9: 4, 10: 6, 12: 18, 13: 15, 18: 12, 19: 22, 20: 31, 21: 17, 22: 6] { r.byHour[hour] = n }
            return r
        }
        func fidelityCustomers(merchantID: String) async throws -> [FidelityCustomer] {
            [FidelityCustomer(userID: "u1", name: "Caio M.", visits: 17, stamps: 10, level: .ouro, isCardFull: true, lastVisit: base),
             FidelityCustomer(userID: "u2", name: "Mariana L.", visits: 8, stamps: 8, level: .prata, lastVisit: base),
             FidelityCustomer(userID: "u3", name: "Lucas S.", visits: 3, stamps: 3, lastVisit: base)]
        }
        func ticketStats(eventID: String) async throws -> TicketStats { TicketStats(total: 120, used: 47) }
        func validateTicket(code: String, eventID: String) async throws -> DoorResult { DoorResult(success: true, message: "Ingresso validado.") }
    }

    struct NoRecognizer: ReceiptTextRecognizing { func text(from imageData: Data) async throws -> String { "" } }

    static var adminBusinessModel: AdminBusinessViewModel { AdminBusinessViewModel(repository: AdminBusinessRepo(), recognizer: NoRecognizer()) }

    static var adminReceiptsModel: AdminBusinessViewModel {
        let model = adminBusinessModel
        model.form = ReceiptParser.form(from: "MERCADO BEIRA MAR\nCNPJ 12.345.678/0001-90\nSUBTOTAL R$ 140,00\nTOTAL R$ 148,90")
        return model
    }

    static var adminContentModel: AdminContentViewModel { AdminContentViewModel(repository: AdminContentRepo()) }

    static var adminModel: AdminViewModel { AdminViewModel(repository: AdminRepo()) }
}
#endif
