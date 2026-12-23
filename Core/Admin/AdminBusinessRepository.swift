import Foundation
import Supabase
import UIKit
import Vision

/// Leitura de texto de uma foto de cupom, feita no aparelho (Apple Vision; nada sai do celular).
protocol ReceiptTextRecognizing: Sendable {
    func text(from imageData: Data) async throws -> String
}

struct VisionReceiptRecognizer: ReceiptTextRecognizing {
    enum Failure: LocalizedError {
        case unreadable, empty
        var errorDescription: String? {
            switch self {
            case .unreadable: "Não foi possível abrir a imagem."
            case .empty: "Nenhum texto encontrado. Tente uma foto mais nítida."
            }
        }
    }

    func text(from imageData: Data) async throws -> String {
        guard let cgImage = UIImage(data: imageData)?.cgImage else { throw Failure.unreadable }
        return try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["pt-BR"]
            request.usesLanguageCorrection = true
            try VNImageRequestHandler(cgImage: cgImage, options: [:]).perform([request])
            let lines = (request.results ?? [])
                .sorted { $0.boundingBox.midY > $1.boundingBox.midY }
                .compactMap { $0.topCandidates(1).first?.string }
            let text = lines.joined(separator: "\n")
            if text.trimmingCharacters(in: .whitespacesAndNewlines).count < 3 { throw Failure.empty }
            return text
        }.value
    }
}

protocol AdminBusinessRepository: Sendable {
    func receipts() async throws -> [FinancialReceipt]
    func saveReceipt(merchantName: String, total: Double, rawText: String, jpeg: Data?) async throws

    /// Só admin ou dono do comércio (conferido no banco).
    func fidelityReport(merchantID: String, days: Int) async throws -> FidelityReport
    func fidelityCustomers(merchantID: String) async throws -> [FidelityCustomer]

    func ticketStats(eventID: String) async throws -> TicketStats
    /// Confere permissão, evento, pagamento e uso anterior, e marca a entrada, tudo no banco.
    func validateTicket(code: String, eventID: String) async throws -> DoorResult
}

private struct ReceiptPayload: Encodable {
    let merchant_name: String
    let total_value: Double
    let raw_text: String
    let image_url: String?
    let status = "processed"

    enum CodingKeys: String, CodingKey { case merchant_name, total_value, raw_text, image_url, status }
}

private struct TicketParams: Encodable { let p_codigo: String; let p_event_id: String }
private struct ReportParams: Encodable { let p_merchant: String; let p_dias: Int }
private struct MembersParams: Encodable { let p_merchant: String; let p_limite = 100 }
private struct TicketRow: Decodable { let status: String? }

struct SupabaseAdminBusinessRepository: AdminBusinessRepository {
    let client: SupabaseClient

    func receipts() async throws -> [FinancialReceipt] {
        let rows: [Lossy<FinancialReceipt>] = try await client.from("financial_receipts").select()
            .order("created_at", ascending: false).limit(2000).execute().value
        return rows.compactMap(\.value)
    }

    func saveReceipt(merchantName: String, total: Double, rawText: String, jpeg: Data?) async throws {
        var imageURL: String?
        if let jpeg {
            let path = "receipt-\(Int(Date().timeIntervalSince1970 * 1000))-\(UUID().uuidString.prefix(6).lowercased()).jpg"
            _ = try await client.storage.from("receipts").upload(path, data: jpeg, options: FileOptions(contentType: "image/jpeg"))
            imageURL = path   // bucket privado: o banco guarda só o caminho (igual ao web)
        }
        let name = merchantName.trimmingCharacters(in: .whitespacesAndNewlines)
        try await client.from("financial_receipts").insert(
            ReceiptPayload(merchant_name: name.isEmpty ? "Estabelecimento Não Identificado" : name,
                           total_value: total, raw_text: rawText, image_url: imageURL)).execute()
    }

    func fidelityReport(merchantID: String, days: Int) async throws -> FidelityReport {
        try await client.rpc("fidelidade_metricas", params: ReportParams(p_merchant: merchantID, p_dias: days)).execute().value
    }

    func fidelityCustomers(merchantID: String) async throws -> [FidelityCustomer] {
        let rows: [Lossy<FidelityCustomer>] = try await client.rpc("fidelidade_membros_lista", params: MembersParams(p_merchant: merchantID)).execute().value
        return rows.compactMap(\.value)
    }

    func ticketStats(eventID: String) async throws -> TicketStats {
        let rows: [TicketRow] = try await client.from("tickets").select("status").eq("event_id", value: eventID).execute().value
        return TicketStats(total: rows.count, used: rows.filter { $0.status == "used" }.count)
    }

    func validateTicket(code: String, eventID: String) async throws -> DoorResult {
        try await client.rpc("validar_ingresso", params: TicketParams(p_codigo: code, p_event_id: eventID)).execute().value
    }
}
