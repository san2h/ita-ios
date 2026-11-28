import XCTest
@testable import Itacare

private final class FakeBusiness: AdminBusinessRepository, @unchecked Sendable {
    var saved: [(String, Double, String, Data?)] = []
    var rows: [CheckInRow] = []
    var belongs = true
    var validated: [String] = []
    var result = DoorResult(success: true, message: "ok")
    var failSave = false

    func receipts() async throws -> [FinancialReceipt] { [FinancialReceipt(id: "1", merchantName: "A", totalValue: 10), FinancialReceipt(id: "2", merchantName: "B", totalValue: 5.5)] }
    func saveReceipt(merchantName: String, total: Double, rawText: String, jpeg: Data?) async throws {
        if failSave { throw URLError(.badServerResponse) }
        saved.append((merchantName, total, rawText, jpeg))
    }
    func checkIns(merchantID: String, since: Date?) async throws -> [CheckInRow] { rows }
    func names(for ids: [String]) async -> [String: String] { ["u1": "Ana"] }
    func ticketStats(eventID: String) async throws -> TicketStats { TicketStats(total: 3, used: 1) }
    func ticketBelongs(code: String, eventID: String) async throws -> Bool { belongs }
    func validateTicket(code: String) async throws -> DoorResult { validated.append(code); return result }
}

private struct FixedRecognizer: ReceiptTextRecognizing {
    let text: String
    func text(from imageData: Data) async throws -> String { text }
}

@MainActor
final class AdminBusinessTests: XCTestCase {
    // MARK: Parser de nota

    func testTotalOnSameLine() {
        XCTAssertEqual(ReceiptParser.total(in: "LOJA X\nITEM 1  5,00\nTOTAL R$ 1.234,56\nOBRIGADO"), "1.234,56")
    }

    func testTotalPrefersRealTotalOverSubtotal() {
        XCTAssertEqual(ReceiptParser.total(in: "MERCADO\nSUBTOTAL R$ 140,00\nTOTAL R$ 148,90"), "148,90")
        XCTAssertEqual(ReceiptParser.total(in: "LOJA\nSUBTOTAL R$ 20,00\nOBRIGADO"), "20,00")
    }

    func testTotalOnFollowingLine() {
        XCTAssertEqual(ReceiptParser.total(in: "MERCADO\nVALOR TOTAL\n\n87,30\nVolte sempre"), "87,30")
    }

    func testTotalFallbackPicksLargestStandaloneAmount() {
        XCTAssertEqual(ReceiptParser.total(in: "CUPOM\n12,00\n45,90\n8,50\nCNPJ"), "45,90")
    }

    func testNumberParsing() {
        XCTAssertEqual(ReceiptParser.number(from: "R$ 1.234,56"), 1234.56)
        XCTAssertEqual(ReceiptParser.number(from: "150,00"), 150)
        XCTAssertEqual(ReceiptParser.number(from: "12.50"), 12.5)
        XCTAssertNil(ReceiptParser.number(from: "abc"))
        XCTAssertNil(ReceiptParser.number(from: ""))
    }

    func testMerchantSkipsShortAndTechnicalLines() {
        XCTAssertEqual(ReceiptParser.merchant(in: "ab\nCód 123\nPadaria do Porto\nTOTAL R$ 3,00"), "Padaria do Porto")
    }

    func testFormValidation() {
        var form = ReceiptForm()
        XCTAssertNotNil(form.validationError)
        form.valueText = "0,00"; XCTAssertNotNil(form.validationError)
        form.valueText = "36,50"; XCTAssertNil(form.validationError)
    }

    // MARK: CSV

    func testCSVEscapesAndBlocksFormulas() {
        XCTAssertEqual(ReceiptCSV.field("Bar, do Zé"), "\"Bar, do Zé\"")
        XCTAssertEqual(ReceiptCSV.field("diz \"oi\""), "\"diz \"\"oi\"\"\"")
        XCTAssertEqual(ReceiptCSV.field("=HYPERLINK(1)"), "'=HYPERLINK(1)")
        let csv = ReceiptCSV.make([FinancialReceipt(id: "1", createdAt: Date(timeIntervalSince1970: 1_795_000_000), merchantName: "Loja", totalValue: 12.5)])
        XCTAssertTrue(csv.hasPrefix("\u{FEFF}ID,Data Lançamento"))
        XCTAssertTrue(csv.contains(",12.50,"))
        XCTAssertTrue(csv.contains("Sem Imagem"))
    }

    // MARK: Fidelidade

    func testFidelityReport() {
        var cal = EventCalendar.calendar; cal.timeZone = EventCalendar.timeZone
        func at(_ hour: Int, day: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: 5))! }
        let rows = [CheckInRow(userID: "U1", createdAt: at(20, day: 1)), CheckInRow(userID: "u1", createdAt: at(20, day: 2)),
                    CheckInRow(userID: "u2", createdAt: at(12, day: 2)), CheckInRow(userID: "u3", createdAt: at(20, day: 3))]
        let report = FidelityReport.make(from: rows)
        XCTAssertEqual(report.totalCheckIns, 4)
        XCTAssertEqual(report.uniqueCustomers, 3)
        XCTAssertEqual(report.returningCustomers, 1)
        XCTAssertEqual(report.returnRate, 33)
        XCTAssertEqual(report.peakHour, 20)
        XCTAssertEqual(report.byHour[20], 3)
        XCTAssertEqual(report.topCustomers.first?.userID, "u1")
        XCTAssertEqual(report.topCustomers.first?.visits, 2)
    }

    func testEmptyReportHasNoPeakOrRate() {
        let report = FidelityReport.make(from: [])
        XCTAssertNil(report.peakHour)
        XCTAssertNil(report.returnRate)
        XCTAssertEqual(report.byHour.count, 24)
    }

    func testLoadReportAttachesNames() async {
        let repo = FakeBusiness(); repo.rows = [CheckInRow(userID: "u1", createdAt: Date())]
        let model = AdminBusinessViewModel(repository: repo, recognizer: FixedRecognizer(text: ""))
        await model.loadReport(merchantID: "m", period: .week)
        XCTAssertEqual(model.report?.topCustomers.first?.name, "Ana")
    }

    // MARK: Promoção

    func testPromotionNoticeValidation() {
        var d = PromotionNoticeDraft()
        XCTAssertNotNil(d.validationError)
        d.merchantID = "m1"; XCTAssertNotNil(d.validationError)
        d.title = "Cerveja em dobro"; XCTAssertNil(d.validationError)
        d.durationHours = 100; XCTAssertNotNil(d.validationError)
    }

    // MARK: Portaria

    func testTicketQRAcceptsIDsRejectsLinksAndJunk() {
        XCTAssertEqual(TicketQR.ticketID(fromQR: " 3f2a-91bc "), "3f2a-91bc")
        XCTAssertNil(TicketQR.ticketID(fromQR: "https://itacare.app/checkin/abc"))
        XCTAssertNil(TicketQR.ticketID(fromQR: ""))
        XCTAssertNil(TicketQR.ticketID(fromQR: String(repeating: "a", count: 65)))
    }

    func testDoorRejectsTicketFromAnotherEventWithoutCallingRPC() async {
        let repo = FakeBusiness(); repo.belongs = false
        let model = AdminBusinessViewModel(repository: repo, recognizer: FixedRecognizer(text: ""))
        await model.validate(scanned: "abc-123", eventID: "e1")
        XCTAssertEqual(model.doorResult?.success, false)
        XCTAssertTrue(repo.validated.isEmpty)
    }

    func testDoorValidatesAndRefreshesStats() async {
        let repo = FakeBusiness()
        let model = AdminBusinessViewModel(repository: repo, recognizer: FixedRecognizer(text: ""))
        await model.validate(scanned: "abc-123", eventID: "e1")
        XCTAssertEqual(repo.validated, ["abc-123"])
        XCTAssertEqual(model.doorResult?.success, true)
        XCTAssertEqual(model.ticketStats, TicketStats(total: 3, used: 1))
    }

    func testDoorInvalidQRDoesNotHitServer() async {
        let repo = FakeBusiness()
        let model = AdminBusinessViewModel(repository: repo, recognizer: FixedRecognizer(text: ""))
        await model.validate(scanned: "https://x.com/?a=b", eventID: "e1")
        XCTAssertEqual(model.doorResult?.success, false)
        XCTAssertTrue(repo.validated.isEmpty)
    }

    // MARK: Salvar nota

    func testSaveReceiptRequiresValueAndKeepsFormOnFailure() async {
        let repo = FakeBusiness()
        let model = AdminBusinessViewModel(repository: repo, recognizer: FixedRecognizer(text: ""))
        let empty = await model.saveReceipt()
        XCTAssertFalse(empty)
        XCTAssertTrue(repo.saved.isEmpty)

        model.form = ReceiptForm(merchantName: "Loja", valueText: "10,00", rawText: "x")
        repo.failSave = true
        let failed = await model.saveReceipt()
        XCTAssertFalse(failed)
        XCTAssertEqual(model.form.valueText, "10,00")

        repo.failSave = false
        let ok = await model.saveReceipt()
        XCTAssertTrue(ok)
        XCTAssertEqual(repo.saved.first?.1, 10)
        XCTAssertTrue(model.form.isEmpty)
    }

    func testTotalReceiptsAndExportNeedsData() async {
        let model = AdminBusinessViewModel(repository: FakeBusiness(), recognizer: FixedRecognizer(text: ""))
        XCTAssertNil(model.exportCSV())
        await model.loadReceipts()
        XCTAssertEqual(model.totalReceipts, 15.5, accuracy: 0.001)
        XCTAssertNotNil(model.exportCSV())
    }
}
