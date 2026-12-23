import Foundation
import Observation
import UIKit

@MainActor
@Observable
final class AdminBusinessViewModel {
    // Finanças
    private(set) var receipts: [FinancialReceipt] = []
    var form = ReceiptForm()
    private(set) var previewData: Data?
    private(set) var isScanning = false
    private(set) var isSaving = false
    private(set) var isLoadingReceipts = false

    // Fidelidade
    private(set) var report: FidelityReport?
    private(set) var customers: [FidelityCustomer] = []
    private(set) var isLoadingReport = false

    // Portaria
    private(set) var ticketStats: TicketStats?
    private(set) var doorResult: DoorResult?
    private(set) var isValidating = false

    private(set) var notice: String?

    let repository: AdminBusinessRepository
    private let recognizer: ReceiptTextRecognizing
    private let now: () -> Date

    init(repository: AdminBusinessRepository, recognizer: ReceiptTextRecognizing = VisionReceiptRecognizer(), now: @escaping () -> Date = Date.init) {
        self.repository = repository; self.recognizer = recognizer; self.now = now
    }

    func clearNotice() { notice = nil }
    func clearDoorResult() { doorResult = nil }

    // MARK: Finanças

    func loadReceipts() async {
        isLoadingReceipts = true; defer { isLoadingReceipts = false }
        do { receipts = try await repository.receipts() } catch { notice = "Não foi possível carregar o histórico de notas." }
    }

    /// Reduz a foto (lado maior 1500 px, JPEG) como no web e lê o texto no aparelho.
    func scan(imageData: Data) async {
        guard !isScanning else { return }
        isScanning = true; defer { isScanning = false }
        guard let jpeg = Self.compressed(imageData) else { notice = "Não foi possível abrir a imagem."; return }
        previewData = jpeg
        form = ReceiptForm()
        do {
            let text = try await recognizer.text(from: jpeg)
            form = ReceiptParser.form(from: text)
            if form.valueText.isEmpty { notice = "Não achei o valor total. Digite manualmente." }
        } catch {
            notice = error.localizedDescription
        }
    }

    func resetReceipt() { previewData = nil; form = ReceiptForm() }

    /// Devolve `true` se salvou.
    func saveReceipt() async -> Bool {
        if let error = form.validationError { notice = error; return false }
        guard !isSaving, let total = form.value else { return false }
        isSaving = true; defer { isSaving = false }
        do {
            try await repository.saveReceipt(merchantName: form.merchantName, total: total, rawText: form.rawText, jpeg: previewData)
        } catch {
            notice = "Não foi possível salvar a nota."
            return false
        }
        resetReceipt()
        notice = "Nota salva no histórico."
        await loadReceipts()
        return true
    }

    /// Grava o CSV numa pasta temporária e devolve o arquivo para compartilhar.
    func exportCSV() -> URL? {
        guard !receipts.isEmpty else { notice = "Não há notas para exportar."; return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("export-financeiro-\(Int(now().timeIntervalSince1970)).csv")
        do { try ReceiptCSV.make(receipts).write(to: url, atomically: true, encoding: .utf8); return url }
        catch { notice = "Não foi possível gerar o arquivo CSV."; return nil }
    }

    var totalReceipts: Double { receipts.reduce(0) { $0 + $1.totalValue } }

    static func compressed(_ data: Data, maxSide: CGFloat = 1500, quality: CGFloat = 0.85) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let longest = max(image.size.width, image.size.height)
        guard longest > 0 else { return nil }
        let scale = min(1, maxSide / longest)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: quality) { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    // MARK: Fidelidade

    func loadReport(merchantID: String, period: FidelityPeriod) async {
        isLoadingReport = true; defer { isLoadingReport = false }
        do {
            async let metrics = repository.fidelityReport(merchantID: merchantID, days: period.days)
            async let members = repository.fidelityCustomers(merchantID: merchantID)
            let (report, list) = try await (metrics, members)
            self.report = report
            customers = Array(list.sorted { $0.visits > $1.visits }.prefix(10))
        } catch is CancellationError {
        } catch {
            clearReport()
            notice = ServerMessage.text(from: error) ?? "Não foi possível carregar a fidelidade deste comércio."
        }
    }

    func clearReport() { report = nil; customers = [] }

    // MARK: Portaria

    func loadTicketStats(eventID: String) async {
        ticketStats = try? await repository.ticketStats(eventID: eventID)
    }

    func validate(scanned: String, eventID: String) async {
        guard let code = TicketQR.ticketID(fromQR: scanned) else {
            doorResult = DoorResult(success: false, message: "QR inválido. Leia o QR do ingresso.")
            return
        }
        guard !isValidating else { return }
        isValidating = true; defer { isValidating = false }
        do {
            doorResult = try await repository.validateTicket(code: code, eventID: eventID)
        }
        catch { doorResult = DoorResult(success: false, message: "Não foi possível conferir agora. Tente de novo antes de liberar.") }
        await loadTicketStats(eventID: eventID)
    }
}
