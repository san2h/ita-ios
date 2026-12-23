import XCTest
@testable import Itacare

private final class FakeBusiness: AdminBusinessRepository, @unchecked Sendable {
    var saved: [(String, Double, String, Data?)] = []
    var customers: [FidelityCustomer] = []
    var askedDays: Int?
    var validated: [String] = []
    var result = DoorResult(success: true, message: "ok")
    var failSave = false

    func receipts() async throws -> [FinancialReceipt] { [FinancialReceipt(id: "1", merchantName: "A", totalValue: 10), FinancialReceipt(id: "2", merchantName: "B", totalValue: 5.5)] }
    func saveReceipt(merchantName: String, total: Double, rawText: String, jpeg: Data?) async throws {
        if failSave { throw URLError(.badServerResponse) }
        saved.append((merchantName, total, rawText, jpeg))
    }
    func fidelityReport(merchantID: String, days: Int) async throws -> FidelityReport { askedDays = days; var r = FidelityReport(); r.members = 4; return r }
    func fidelityCustomers(merchantID: String) async throws -> [FidelityCustomer] { customers }
    func ticketStats(eventID: String) async throws -> TicketStats { TicketStats(total: 3, used: 1) }
    func validateTicket(code: String, eventID: String) async throws -> DoorResult { validated.append("\(eventID):\(code)"); return result }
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

    func testFidelityReportDecoding() throws {
        let json = #"{"dias":30,"membros":12,"novos":3,"visitas":20,"recorrentes":5,"taxa_retorno":41.7,"resgates":2,"por_hora":[{"hora":0,"visitas":0},{"hora":20,"visitas":9},{"hora":99,"visitas":50}]}"#
        let report = try JSONDecoder().decode(FidelityReport.self, from: Data(json.utf8))
        XCTAssertEqual(report.members, 12)
        XCTAssertEqual(report.returnRate, 41.7, accuracy: 0.01)
        XCTAssertEqual(report.peakHour, 20)
        XCTAssertNil(FidelityReport().peakHour)
    }

    func testLoadReportSortsCustomersByVisits() async {
        let repo = FakeBusiness()
        repo.customers = [FidelityCustomer(userID: "a", name: "Ana S.", visits: 2), FidelityCustomer(userID: "b", name: "Bia", visits: 9)]
        let model = AdminBusinessViewModel(repository: repo, recognizer: FixedRecognizer(text: ""))
        await model.loadReport(merchantID: "m", period: .week)
        XCTAssertEqual(repo.askedDays, 7)
        XCTAssertEqual(model.report?.members, 4)
        XCTAssertEqual(model.customers.map(\.name), ["Bia", "Ana S."])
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

    func testDoorResultDecodesServerAnswer() throws {
        let ok = try JSONDecoder().decode(DoorResult.self, from: Data(#"{"ok":true,"resultado":"liberado","mensagem":"Entrada liberada!","comprador":"Ana","ingressos_no_pedido":3}"#.utf8))
        XCTAssertTrue(ok.success)
        XCTAssertEqual(ok.message, "Entrada liberada!\nComprador: Ana\nPedido com 3 ingressos")
        let other = try JSONDecoder().decode(DoorResult.self, from: Data(#"{"ok":false,"resultado":"outro_evento","mensagem":"Este ingresso é de outro evento."}"#.utf8))
        XCTAssertEqual(other, DoorResult(success: false, message: "Este ingresso é de outro evento."))
    }

    func testDoorValidatesAndRefreshesStats() async {
        let repo = FakeBusiness()
        let model = AdminBusinessViewModel(repository: repo, recognizer: FixedRecognizer(text: ""))
        await model.validate(scanned: "abc-123", eventID: "e1")
        XCTAssertEqual(repo.validated, ["e1:abc-123"])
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
