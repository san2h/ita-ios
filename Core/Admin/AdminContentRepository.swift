import Foundation
import Supabase

protocol AdminContentRepository: Sendable {
    func places() async throws -> [AdminPlace]
    func savePlace(_ draft: PlaceDraft, editingID: String?) async throws

    /// Código secreto do QR do local (`renew` gera outro e invalida o anterior).
    func qrToken(_ kind: AdminQR.Kind, merchantID: String, renew: Bool) async throws -> String

    func claims() async throws -> [AdminClaim]
    func decideClaim(id: String, approve: Bool) async throws

    func promotions() async throws -> [AdminPromotion]
    func createPromotion(_ draft: PromotionNoticeDraft) async throws
    func updatePromotion(_ promotion: AdminPromotion) async throws
    func deletePromotion(id: String) async throws

    func clubs() async throws -> [Club]
    func saveClub(_ draft: ClubDraft, editingID: String?) async throws
    func deleteClub(id: String) async throws
}

private func blankToNil(_ text: String) -> String? {
    let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
    return t.isEmpty ? nil : t
}

/// Sempre grava todas as chaves (texto vazio vira `null`), para o admin conseguir limpar um campo.
private struct PlacePayload: Encodable {
    let name, category: String
    let description, address: String?
    let latitude, longitude: Double?
    let has_delivery, is_partner: Bool
    let image_url, reservation_url, menu_url, shop_url, service_url: String?

    enum CodingKeys: String, CodingKey {
        case name, category, description, address, latitude, longitude, has_delivery, is_partner
        case image_url, reservation_url, menu_url, shop_url, service_url
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name); try c.encode(category, forKey: .category)
        try c.encode(description, forKey: .description); try c.encode(address, forKey: .address)
        try c.encode(latitude, forKey: .latitude); try c.encode(longitude, forKey: .longitude)
        try c.encode(has_delivery, forKey: .has_delivery); try c.encode(is_partner, forKey: .is_partner)
        try c.encode(image_url, forKey: .image_url); try c.encode(reservation_url, forKey: .reservation_url)
        try c.encode(menu_url, forKey: .menu_url); try c.encode(shop_url, forKey: .shop_url)
        try c.encode(service_url, forKey: .service_url)
    }
}

private struct ClaimParams: Encodable { let claim_id: String }
private struct QRTokenParams: Encodable { let p_merchant: String; let p_novo: Bool }
private struct PromotionNoticePayload: Encodable {
    let merchant_id: String
    let title: String
    let description: String
    let promo_type = "push_general"
    let is_top_ad = false
    let duration_hours: Int
    let discount_value: String?
    let start_date: String
    let is_random_time = true
    let has_extra_photos = false
    let status = "active"
    let clicks_count = 0
}

private struct PromotionUpdate: Encodable { let title: String; let description: String; let status: String }

private struct ClubPayload: Encodable {
    let name: String
    let description: String
    let category: String
    let image_url: String?
    let is_paid: Bool
    let price: Double
    let member_limit: Int?

    enum CodingKeys: String, CodingKey { case name, description, category, image_url, is_paid, price, member_limit }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name); try c.encode(description, forKey: .description)
        try c.encode(category, forKey: .category); try c.encode(image_url, forKey: .image_url)
        try c.encode(is_paid, forKey: .is_paid); try c.encode(price, forKey: .price)
        try c.encode(member_limit, forKey: .member_limit)
    }
}

struct SupabaseAdminContentRepository: AdminContentRepository {
    let client: SupabaseClient

    func qrToken(_ kind: AdminQR.Kind, merchantID: String, renew: Bool) async throws -> String {
        try await client.rpc(kind.rpc, params: QRTokenParams(p_merchant: merchantID, p_novo: renew)).execute().value
    }

    func places() async throws -> [AdminPlace] {
        let rows: [Lossy<AdminPlace>] = try await client.from("merchants").select().order("name", ascending: true).limit(1000).execute().value
        return rows.compactMap(\.value)
    }

    func savePlace(_ draft: PlaceDraft, editingID: String?) async throws {
        let payload = PlacePayload(
            name: draft.name.trimmingCharacters(in: .whitespacesAndNewlines),
            category: draft.category.trimmingCharacters(in: .whitespacesAndNewlines),
            description: blankToNil(draft.description), address: blankToNil(draft.address),
            latitude: draft.latitude, longitude: draft.longitude,
            has_delivery: draft.hasDelivery, is_partner: draft.isPartner,
            image_url: blankToNil(draft.imageURL), reservation_url: blankToNil(draft.reservationURL),
            menu_url: blankToNil(draft.menuURL), shop_url: blankToNil(draft.shopURL), service_url: blankToNil(draft.serviceURL))
        if let editingID {
            try await client.from("merchants").update(payload).eq("id", value: editingID).execute()
        } else {
            try await client.from("merchants").insert(payload).execute()
        }
    }

    func claims() async throws -> [AdminClaim] {
        let rows: [Lossy<AdminClaim>] = try await client.from("merchant_claims")
            .select("id, user_id, status, notes, created_at, merchants(name, category)")
            .eq("status", value: "pending").order("created_at", ascending: false).execute().value
        return rows.compactMap(\.value)
    }

    func decideClaim(id: String, approve: Bool) async throws {
        try await client.rpc(approve ? "approve_merchant_claim" : "reject_merchant_claim", params: ClaimParams(claim_id: id)).execute()
    }

    func promotions() async throws -> [AdminPromotion] {
        let rows: [Lossy<AdminPromotion>] = try await client.from("merchant_promotions").select()
            .order("created_at", ascending: false).limit(200).execute().value
        return rows.compactMap(\.value)
    }

    func createPromotion(_ draft: PromotionNoticeDraft) async throws {
        let day = DateFormatter(); day.locale = Locale(identifier: "en_US_POSIX"); day.timeZone = EventCalendar.timeZone; day.dateFormat = "yyyy-MM-dd"
        try await client.from("merchant_promotions").insert(PromotionNoticePayload(
            merchant_id: draft.merchantID, title: draft.title.trimmingCharacters(in: .whitespacesAndNewlines),
            description: draft.description.trimmingCharacters(in: .whitespacesAndNewlines), duration_hours: draft.durationHours,
            discount_value: blankToNil(draft.discountText), start_date: day.string(from: Date()))).execute()
    }

    func updatePromotion(_ promotion: AdminPromotion) async throws {
        try await client.from("merchant_promotions")
            .update(PromotionUpdate(title: promotion.title, description: promotion.description, status: promotion.status))
            .eq("id", value: promotion.id).execute()
    }

    func deletePromotion(id: String) async throws {
        try await client.from("merchant_promotions").delete().eq("id", value: id).execute()
    }

    func clubs() async throws -> [Club] {
        let rows: [Lossy<Club>] = try await client.from("clubs").select().order("name", ascending: true).execute().value
        return rows.compactMap(\.value)
    }

    func saveClub(_ draft: ClubDraft, editingID: String?) async throws {
        let payload = ClubPayload(name: draft.name.trimmingCharacters(in: .whitespacesAndNewlines),
                                  description: draft.description.trimmingCharacters(in: .whitespacesAndNewlines),
                                  category: blankToNil(draft.category) ?? "Geral", image_url: blankToNil(draft.imageURL),
                                  is_paid: draft.isPaid, price: draft.price, member_limit: draft.memberLimit)
        if let editingID {
            try await client.from("clubs").update(payload).eq("id", value: editingID).execute()
        } else {
            try await client.from("clubs").insert(payload).execute()
        }
    }

    func deleteClub(id: String) async throws {
        try await client.from("clubs").delete().eq("id", value: id).execute()
    }
}
