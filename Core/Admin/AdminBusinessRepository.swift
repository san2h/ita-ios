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

    func checkIns(merchantID: String, since: Date?) async throws -> [CheckInRow]
    func names(for ids: [String]) async -> [String: String]

    func ticketStats(eventID: String) async throws -> TicketStats
    /// `true` se o ingresso é deste evento (a RPC só recebe o id do ingresso).
    func ticketBelongs(code: String, eventID: String) async throws -> Bool
    func validateTicket(code: String) async throws -> DoorResult
}

private struct ReceiptPayload: Encodable {
    let merchant_name: String
    let total_value: Double
    let raw_text: String
    let image_url: String?
    let status = "processed"

    enum CodingKeys: String, CodingKey { case merchant_name, total_value, raw_text, image_url, status }
}

private struct TicketParams: Encodable { let p_ticket_id: String }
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
            imageURL = AppConfig.supabaseURL.appendingPathComponent("storage/v1/object/public/receipts").appendingPathComponent(path).absoluteString
        }
        let name = merchantName.trimmingCharacters(in: .whitespacesAndNewlines)
        try await client.from("financial_receipts").insert(
            ReceiptPayload(merchant_name: name.isEmpty ? "Estabelecimento Não Identificado" : name,
                           total_value: total, raw_text: rawText, image_url: imageURL)).execute()
    }

    func checkIns(merchantID: String, since: Date?) async throws -> [CheckInRow] {
        var query = client.from("merchant_checkins").select("user_id, created_at").eq("merchant_id", value: merchantID)
        if let since { query = query.gte("created_at", value: ISO8601DateFormatter().string(from: since)) }
        let rows: [Lossy<CheckInRow>] = try await query.order("created_at", ascending: false).limit(5000).execute().value
        return rows.compactMap(\.value)
    }

    func names(for ids: [String]) async -> [String: String] {
        await SupabaseProfileNames(client: client).names(for: ids)
    }

    func ticketStats(eventID: String) async throws -> TicketStats {
        let rows: [TicketRow] = try await client.from("tickets").select("status").eq("event_id", value: eventID).execute().value
        return TicketStats(total: rows.count, used: rows.filter { $0.status == "used" }.count)
    }

    func ticketBelongs(code: String, eventID: String) async throws -> Bool {
        let rows: [TicketRow] = try await client.from("tickets").select("status")
            .eq("id", value: code).eq("event_id", value: eventID).limit(1).execute().value
        return !rows.isEmpty
    }

    func validateTicket(code: String) async throws -> DoorResult {
        try await client.rpc("validate_event_ticket", params: TicketParams(p_ticket_id: code)).execute().value
    }
}
