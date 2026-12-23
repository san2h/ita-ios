import XCTest
@testable import Itacare

private final class FakeAdmin: AdminRepository, @unchecked Sendable {
    var reportList: [AdminReport] = []
    var failReports = false
    var reviewed: [(String, String)] = []
    var removed: [String] = []
    var savedEvents: [(EventDraft, String?)] = []
    var failSave = false
    var options: [String] = []

    func reports() async throws -> [AdminReport] { if failReports { throw URLError(.badServerResponse) }; return reportList }
    func review(reportID: String, status: String) async throws {
        reviewed.append((reportID, status))
        reportList = reportList.map { $0.id == reportID ? AdminReport(id: $0.id, contentType: $0.contentType, reason: $0.reason, status: status) : $0 }
    }
    func removeContent(reportID: String) async throws -> String { removed.append(reportID); return "conteúdo removido" }
    func metrics() async throws -> AdminMetrics { AdminMetrics(users: 10, merchants: 5, checkins30d: 3, upcomingEvents: 2, openReports: reportList.filter(\.isOpen).count) }
    func saveEvent(_ draft: EventDraft, editingID: String?) async throws { if failSave { throw URLError(.badURL) }; savedEvents.append((draft, editingID)) }
    func deleteEvent(id: String) async throws {}
    func saveAtitude(kind: AtitudeKind, draft: AtitudeDraft, editingID: String?) async throws { if failSave { throw URLError(.badURL) } }
    func pendingLeagueRequests(leagueID: String) async throws -> [LeagueRequest] { [] }
    func decideLeagueRequest(id: String, approve: Bool) async throws {}
    func startLeague(id: String) async throws {}
    func addPollOption(pollID: String, text: String) async throws { options.append(text) }
}

final class AdminModelTests: XCTestCase {
    func testReportDecoding() throws {
        let json = #"{"id":"r1","created_at":"2026-11-28T16:30:00.123456+00:00","target_type":"club_message","target_id":"9","reason":"golpe","status":"open","target_user_id":"U1","details":"pediu Pix"}"#
        let r = try JSONDecoder().decode(AdminReport.self, from: Data(json.utf8))
        XCTAssertNotNil(r.createdAt)
        XCTAssertEqual(r.typeTitle, "Mensagem de clube")
        XCTAssertEqual(r.reasonTitle, "Golpe ou fraude")
        XCTAssertEqual(r.reportedID, "u1")
        XCTAssertTrue(r.isOpen)
        XCTAssertTrue(r.canRemoveContent)
        XCTAssertFalse(AdminReport(id: "x", contentType: "user", reason: "r").canRemoveContent)
    }

    func testEveryReportTypeHasATitle() {
        for type in ["servico", "vaga", "carona", "perfil", "club_message", "club_photo", "user", "service", "ride", "product", "rental", "alert",
                     "service_message", "ride_message", "product_message", "rental_message", "delivery", "delivery_message"] {
            XCTAssertNotNil(AdminReport.typeNames[type], type)
        }
    }

    func testEventDraftValidation() {
        var d = EventDraft()
        XCTAssertNotNil(d.validationError)
        d.title = "Feira"; d.dateText = "2026-12-05"
        XCTAssertNil(d.validationError)
        d.isFree = false
        XCTAssertNotNil(d.validationError)
        d.priceText = "30,50"
        XCTAssertEqual(d.price, 30.5)
        XCTAssertNil(d.validationError)
        d.imageURL = "javascript:x"
        XCTAssertNotNil(d.validationError)
        d.imageURL = ""; d.dateText = "05/12/2026"
        XCTAssertNotNil(d.validationError)
    }

    func testAtitudeDraftValidation() {
        var d = AtitudeDraft(kind: .votacoes)
        XCTAssertEqual(d.status, "Aberta")
        XCTAssertNotNil(d.validationError(kind: .votacoes))
        d.title = "Nome do parque"
        XCTAssertNil(d.validationError(kind: .votacoes))
        d.endDateText = "amanhã"
        XCTAssertNotNil(d.validationError(kind: .votacoes))
        XCTAssertEqual(AtitudeDraft(kind: .projetos).category, "Meio Ambiente")
    }
}

@MainActor
final class AdminViewModelTests: XCTestCase {
    func testLoadAndReview() async {
        let repo = FakeAdmin()
        repo.reportList = [AdminReport(id: "a", contentType: "ride", contentID: "9", reason: "x"), AdminReport(id: "b", contentType: "user", reason: "y", status: "resolved")]
        let model = AdminViewModel(repository: repo)
        await model.load()
        XCTAssertEqual(model.openReports.map(\.id), ["a"])
        XCTAssertEqual(model.closedReports.map(\.id), ["b"])
        XCTAssertEqual(model.metrics?.users, 10)
        await model.review(model.openReports[0], status: "dismissed")
        XCTAssertTrue(model.openReports.isEmpty)
        XCTAssertEqual(repo.reviewed.first?.1, "dismissed")
    }

    func testRemoveContentSkipsUserReports() async {
        let repo = FakeAdmin()
        let model = AdminViewModel(repository: repo)
        await model.removeContent(of: AdminReport(id: "u", contentType: "user", reason: "r"))
        XCTAssertTrue(repo.removed.isEmpty)
        await model.removeContent(of: AdminReport(id: "p", contentType: "product", contentID: "9", reason: "r"))
        XCTAssertEqual(repo.removed, ["p"])
        XCTAssertEqual(model.notice, "Conteúdo removido")
    }

    func testLoadFailureFlag() async {
        let repo = FakeAdmin(); repo.failReports = true
        let model = AdminViewModel(repository: repo)
        await model.load()
        XCTAssertTrue(model.loadFailed)
    }

    func testSaveEventValidatesBeforeCallingServer() async {
        let repo = FakeAdmin()
        let model = AdminViewModel(repository: repo)
        let ok = await model.saveEvent(EventDraft(), editingID: nil)
        XCTAssertFalse(ok)
        XCTAssertTrue(repo.savedEvents.isEmpty)
        XCTAssertNotNil(model.notice)
        var d = EventDraft(); d.title = "Show"; d.dateText = "2026-12-05"
        let saved = await model.saveEvent(d, editingID: "e1")
        XCTAssertTrue(saved)
        XCTAssertEqual(repo.savedEvents.first?.1, "e1")
        repo.failSave = true
        let failed = await model.saveEvent(d, editingID: nil)
        XCTAssertFalse(failed)
    }

    func testAddOptionLimits() async {
        let repo = FakeAdmin()
        let model = AdminViewModel(repository: repo)
        let empty = await model.addOption(pollID: "p", text: "   ")
        XCTAssertFalse(empty)
        let ok = await model.addOption(pollID: "p", text: " Parque ")
        XCTAssertTrue(ok)
        XCTAssertEqual(repo.options, ["Parque"])
    }
}
