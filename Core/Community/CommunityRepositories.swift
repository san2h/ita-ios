import Foundation
import Supabase

// MARK: Protocolos

/// Envio de fotos para o bucket público `images`; devolve a URL pública.
protocol MediaUploading: Sendable {
    func upload(jpeg: Data, folder: String) async throws -> String
}

protocol ServicesRepository: Sendable {
    func providers() async throws -> [ServiceProvider]
    func save(_ draft: ServiceDraft, photoURLs: [String], userID: String, editingID: String?) async throws
    func delete(id: String) async throws
    /// Cria a avaliação, ou edita a minha (`editingID`). A média é calculada pelo banco.
    func review(providerID: String, userID: String, userName: String, rating: Int, comment: String, editingID: String?) async throws
    func myReviews(userID: String) async throws -> [ServiceReview]
    /// Serviços que o usuário contratou e os dois lados confirmaram (liberam a avaliação).
    func completedProviderIDs(userID: String) async throws -> Set<String>
}

/// "Serviço realizado" no chat (RPC `servico_marcar_realizado`).
protocol ServiceCompleting: Sendable {
    func latest(providerID: String, clientID: String) async throws -> ServiceAttendance?
    /// `clientID` só é usado quando quem marca é o prestador.
    func markDone(providerID: String, clientID: String?) async throws
}

protocol RidesRepository: Sendable {
    func openRides() async throws -> [Ride]
    /// Devolve o id da carona criada (usado como referência do XP).
    func create(_ draft: RideDraft, driverID: String, driverName: String) async throws -> String?
    func close(id: String) async throws
}

protocol MarketRepository: Sendable {
    func products() async throws -> [MarketProduct]
    func create(_ draft: MarketProductDraft, imageURL: String?, sellerID: String, sellerName: String) async throws
    func delete(id: String) async throws
}

protocol RentalsRepository: Sendable {
    func rentals() async throws -> [Rental]
    func save(_ draft: RentalDraft, photoURLs: [String], hostID: String, hostName: String, editingID: String?) async throws -> String?
    func delete(id: String) async throws
    func isLiked(rentalID: String, userID: String) async throws -> Bool
    func isFollowing(rentalID: String, userID: String) async throws -> Bool
    func setLiked(_ liked: Bool, rental: Rental, userID: String) async throws
    func setFollowing(_ following: Bool, rental: Rental, userID: String) async throws
}

/// Chat de um anúncio (Serviços, Caronas, Mercado ou BnB).
protocol ThreadRepository: Sendable {
    func messages(kind: ListingKind, threadID: String, userID: String) async throws -> [ThreadMessage]
    func send(kind: ListingKind, threadID: String, senderID: String, receiverID: String?, content: String, imageURL: String?) async throws
}

protocol SalveRepository: Sendable {
    func contacts(userID: String) async throws -> [SOSContact]
    func setStatus(_ status: SOSContact.Status, senderID: String?, userID: String, contactID: String) async throws
    func alerts() async throws -> [SafetyAlert]
    func create(level: SOSLevel, description: String, latitude: Double?, longitude: Double?, user: (id: String, name: String), notified: [String]) async throws
    func resolve(alertID: String) async throws
}

// MARK: Supabase

private func publicURL(_ path: String) -> String {
    AppConfig.supabaseURL.appendingPathComponent("storage/v1/object/public/images").appendingPathComponent(path).absoluteString
}

struct SupabaseMediaUploader: MediaUploading {
    let client: SupabaseClient

    func upload(jpeg: Data, folder: String) async throws -> String {
        // O id na frente é o que a exclusão de conta (`delete-account`) usa para achar e apagar os arquivos da pessoa.
        let owner = client.auth.currentUser.map { "\($0.id.uuidString.lowercased())-" } ?? ""
        let name = "\(owner)\(Int(Date().timeIntervalSince1970 * 1000))-\(UUID().uuidString.prefix(8).lowercased()).jpg"
        let path = "\(folder)/\(name)"
        _ = try await client.storage.from("images").upload(path, data: jpeg, options: FileOptions(contentType: "image/jpeg"))
        return publicURL(path)
    }
}

private struct ServicePayload: Encodable {
    let name: String
    let description: String
    let price_range: String
    let pix_key: String?
    let photo_urls: [String]
    let user_id: String?
    let isJob: Bool
    let job_type: String?

    enum CodingKeys: String, CodingKey { case name, description, price_range, pix_key, photo_urls, user_id, kind, job_type }

    /// `kind`/`job_type` só vão no envio de vaga (que não tem Pix), como no web.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        try c.encode(description, forKey: .description)
        try c.encode(price_range, forKey: .price_range)
        try c.encode(photo_urls, forKey: .photo_urls)
        try c.encodeIfPresent(user_id, forKey: .user_id)
        if isJob {
            try c.encodeNil(forKey: .pix_key)
            try c.encode("job", forKey: .kind)
            try c.encode(job_type, forKey: .job_type)
        } else {
            try c.encode(pix_key, forKey: .pix_key)
        }
    }
}

private struct ReviewPayload: Encodable {
    let provider_id: String
    let user_id: String
    let user_name: String
    let rating: Int
    let comment: String
}

private struct ReviewUpdate: Encodable { let rating: Int; let comment: String }

private struct CompletedRow: Decodable {
    let providerID: String?
    let isDone: Bool
    enum CodingKeys: String, CodingKey { case providerID = "provider_id", done = "concluido_em" }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        providerID = c.lenientString(.providerID)
        isDone = c.lenientString(.done) != nil
    }
}

struct SupabaseServiceCompletion: ServiceCompleting {
    let client: SupabaseClient

    private struct Params: Encodable { let p_provider: String; let p_cliente: String? }

    func latest(providerID: String, clientID: String) async throws -> ServiceAttendance? {
        let rows: [ServiceAttendance] = try await client.from("service_atendimentos")
            .select("cliente_confirmou_em, prestador_confirmou_em, concluido_em")
            .eq("provider_id", value: providerID).eq("cliente_id", value: clientID)
            .order("created_at", ascending: false).limit(1).execute().value
        return rows.first
    }

    func markDone(providerID: String, clientID: String?) async throws {
        try await client.rpc("servico_marcar_realizado", params: Params(p_provider: providerID, p_cliente: clientID)).execute()
    }
}

struct SupabaseServicesRepository: ServicesRepository {
    let client: SupabaseClient

    func providers() async throws -> [ServiceProvider] {
        let rows: [Lossy<ServiceProvider>] = try await client.from("service_providers").select()
            .order("created_at", ascending: false).execute().value
        return rows.compactMap(\.value)
    }

    func save(_ draft: ServiceDraft, photoURLs: [String], userID: String, editingID: String?) async throws {
        let payload = ServicePayload(name: draft.name.trimmed, description: draft.description.trimmed, price_range: draft.priceRange.trimmed,
                                     pix_key: draft.pixKey.trimmed, photo_urls: photoURLs, user_id: editingID == nil ? userID : nil,
                                     isJob: draft.isJob, job_type: draft.jobType?.rawValue)
        if let editingID {
            try await client.from("service_providers").update(payload).eq("id", value: editingID).execute()
        } else {
            try await client.from("service_providers").insert(payload).execute()
        }
    }

    func delete(id: String) async throws {
        try await client.from("service_providers").delete().eq("id", value: id).execute()
    }

    func review(providerID: String, userID: String, userName: String, rating: Int, comment: String, editingID: String?) async throws {
        if let editingID {
            try await client.from("service_reviews").update(ReviewUpdate(rating: rating, comment: comment)).eq("id", value: editingID).execute()
        } else {
            try await client.from("service_reviews").insert(ReviewPayload(
                provider_id: providerID, user_id: userID, user_name: userName, rating: rating, comment: comment)).execute()
        }
    }

    func myReviews(userID: String) async throws -> [ServiceReview] {
        let rows: [Lossy<ServiceReview>] = try await client.from("service_reviews").select("id, provider_id, rating, comment")
            .eq("user_id", value: userID).execute().value
        return rows.compactMap(\.value)
    }

    func completedProviderIDs(userID: String) async throws -> Set<String> {
        let rows: [CompletedRow] = try await client.from("service_atendimentos").select("provider_id, concluido_em")
            .eq("cliente_id", value: userID).execute().value
        return Set(rows.filter(\.isDone).compactMap(\.providerID))
    }
}

private struct RidePayload: Encodable {
    let origin: String
    let destination: String
    let date: String
    let time: String
    let seats_available: Int
    let price_per_seat: Double
    let driver_id: String
    let driver_name: String
    let status: String
}

private struct IDRow: Decodable { let id: String? }

struct SupabaseRidesRepository: RidesRepository {
    let client: SupabaseClient

    func openRides() async throws -> [Ride] {
        let rows: [Lossy<Ride>] = try await client.from("rides").select().eq("status", value: "open")
            .order("date", ascending: true).execute().value
        return rows.compactMap(\.value)
    }

    func create(_ draft: RideDraft, driverID: String, driverName: String) async throws -> String? {
        let time = DateFormatter()
        time.locale = Locale(identifier: "en_US_POSIX")
        time.timeZone = TideCalculator.timeZone
        time.dateFormat = "HH:mm"
        let payload = RidePayload(
            origin: draft.origin.trimmed, destination: draft.destination.trimmed,
            date: Ride.dayFormatter.string(from: draft.day), time: time.string(from: draft.time),
            seats_available: draft.seats, price_per_seat: draft.priceValue ?? 0,
            driver_id: driverID, driver_name: driverName, status: "open")
        let rows: [IDRow] = try await client.from("rides").insert(payload).select("id").execute().value
        return rows.first?.id
    }

    func close(id: String) async throws {
        try await client.from("rides").delete().eq("id", value: id).execute()
    }
}

private struct ProductPayload: Encodable {
    let title: String
    let description: String
    let price: Double
    let category: String
    let condition: String
    let type: String
    let image_url: String?
    let seller_id: String
    let seller_name: String
    let status: String
}

struct SupabaseMarketRepository: MarketRepository {
    let client: SupabaseClient

    func products() async throws -> [MarketProduct] {
        let rows: [Lossy<MarketProduct>] = try await client.from("products").select().eq("status", value: "approved")
            .order("created_at", ascending: false).execute().value
        return rows.compactMap(\.value)
    }

    func create(_ draft: MarketProductDraft, imageURL: String?, sellerID: String, sellerName: String) async throws {
        let payload = ProductPayload(
            title: draft.title.trimmed, description: draft.description.trimmed, price: draft.type == "troca" ? 0 : (draft.priceValue ?? 0),
            category: draft.category, condition: draft.condition, type: draft.type, image_url: imageURL,
            seller_id: sellerID, seller_name: sellerName, status: "approved")
        try await client.from("products").insert(payload).execute()
    }

    func delete(id: String) async throws {
        try await client.from("products").delete().eq("id", value: id).execute()
    }
}

private struct RentalPayload: Encodable {
    let title: String
    let description: String
    let property_type: String
    let bedrooms: Int
    let beds: Int
    let bathrooms: Int
    let max_guests: Int
    let price_per_night: Double
    let address: String
    let instagram: String
    let amenities: [String]
    let checkin: String
    let checkout: String
    let rules: String
    let host_bio: String
    let image_url: String?
    let photo_urls: [String]
    let host_id: String
    let host_name: String
    let status: String
}

private struct RentalSocialRow: Encodable { let rental_id: String; let user_id: String }
private struct LikesUpdate: Encodable { let likes_count: Int }
private struct FollowersUpdate: Encodable { let followers_count: Int }

struct SupabaseRentalsRepository: RentalsRepository {
    let client: SupabaseClient

    func rentals() async throws -> [Rental] {
        let rows: [Lossy<Rental>] = try await client.from("rentals").select().eq("status", value: "active")
            .order("created_at", ascending: false).execute().value
        return rows.compactMap(\.value)
    }

    func save(_ draft: RentalDraft, photoURLs: [String], hostID: String, hostName: String, editingID: String?) async throws -> String? {
        let payload = RentalPayload(
            title: draft.title.trimmed, description: draft.description.trimmed, property_type: draft.propertyType,
            bedrooms: draft.bedrooms, beds: draft.beds, bathrooms: draft.bathrooms, max_guests: draft.maxGuests,
            price_per_night: draft.priceValue ?? 0, address: draft.address.trimmed, instagram: draft.instagram.trimmed,
            amenities: RentalOptions.amenities.filter(draft.amenities.contains), checkin: draft.checkin, checkout: draft.checkout,
            rules: draft.rules.trimmed, host_bio: draft.hostBio.trimmed, image_url: photoURLs.first, photo_urls: photoURLs,
            host_id: hostID, host_name: hostName, status: "active")
        if let editingID {
            try await client.from("rentals").update(payload).eq("id", value: editingID).execute()
            return editingID
        }
        let rows: [IDRow] = try await client.from("rentals").insert(payload).select("id").execute().value
        return rows.first?.id
    }

    func delete(id: String) async throws {
        try await client.from("rentals").delete().eq("id", value: id).execute()
    }

    func isLiked(rentalID: String, userID: String) async throws -> Bool {
        let rows: [IDRow] = try await client.from("rental_likes").select("id")
            .eq("rental_id", value: rentalID).eq("user_id", value: userID).execute().value
        return !rows.isEmpty
    }

    func isFollowing(rentalID: String, userID: String) async throws -> Bool {
        let rows: [IDRow] = try await client.from("rental_follows").select("id")
            .eq("rental_id", value: rentalID).eq("user_id", value: userID).execute().value
        return !rows.isEmpty
    }

    func setLiked(_ liked: Bool, rental: Rental, userID: String) async throws {
        if liked {
            try await client.from("rental_likes").insert(RentalSocialRow(rental_id: rental.id, user_id: userID)).execute()
        } else {
            try await client.from("rental_likes").delete().eq("rental_id", value: rental.id).eq("user_id", value: userID).execute()
        }
        // Contador de apoio; se falhar, a curtida já foi gravada.
        let count = Swift.max(0, rental.likesCount + (liked ? 1 : -1))
        _ = try? await client.from("rentals").update(LikesUpdate(likes_count: count)).eq("id", value: rental.id).execute()
    }

    func setFollowing(_ following: Bool, rental: Rental, userID: String) async throws {
        if following {
            try await client.from("rental_follows").insert(RentalSocialRow(rental_id: rental.id, user_id: userID)).execute()
        } else {
            try await client.from("rental_follows").delete().eq("rental_id", value: rental.id).eq("user_id", value: userID).execute()
        }
        let count = Swift.max(0, rental.followersCount + (following ? 1 : -1))
        _ = try? await client.from("rentals").update(FollowersUpdate(followers_count: count)).eq("id", value: rental.id).execute()
    }
}

private struct NameRow: Decodable {
    let id: String?
    let full_name: String?
}

struct SupabaseThreadRepository: ThreadRepository {
    let client: SupabaseClient

    func messages(kind: ListingKind, threadID: String, userID: String) async throws -> [ThreadMessage] {
        let me = userID.lowercased()
        var query = client.from(kind.messagesTable).select().eq(kind.threadColumn, value: threadID)
        if kind.hasReceiver { query = query.or("sender_id.eq.\(me),receiver_id.eq.\(me)") }
        let rows: [Lossy<ThreadMessage>] = try await query
            .order("created_at", ascending: true)
            .limit(300)
            .execute().value
        var messages = rows.compactMap(\.value)
        let ids = Array(Set(messages.map(\.senderID)))
        if !ids.isEmpty, let names: [NameRow] = try? await client.from("profiles").select("id, full_name").in("id", values: ids).execute().value {
            let byID = Dictionary(names.compactMap { row in row.id.map { ($0.lowercased(), row.full_name) } }, uniquingKeysWith: { first, _ in first })
            for index in messages.indices { messages[index].authorName = byID[messages[index].senderID] ?? nil }
        }
        return messages
    }

    func send(kind: ListingKind, threadID: String, senderID: String, receiverID: String?, content: String, imageURL: String?) async throws {
        var payload = [kind.threadColumn: threadID, "sender_id": senderID, "content": content]
        if let receiverID, kind.hasReceiver { payload["receiver_id"] = receiverID }
        if let imageURL, kind.supportsImages { payload["image_url"] = imageURL }
        try await client.from(kind.messagesTable).insert(payload).execute()
    }
}

private struct FriendRow: Decodable {
    let id: String?
    let user_id: String?
    let friend_id: String?
    let salve_status: String?
    let salve_sender_id: String?

    enum CodingKeys: String, CodingKey { case id, user_id, friend_id, salve_status, salve_sender_id }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.lenientString(.id)
        user_id = c.lenientString(.user_id)
        friend_id = c.lenientString(.friend_id)
        salve_status = c.lenientString(.salve_status)
        salve_sender_id = c.lenientString(.salve_sender_id)
    }
}

private struct ContactProfile: Decodable {
    let id: String?
    let full_name: String?
    let avatar_url: String?
}

private struct SalveUpdate: Encodable {
    let salve_status: String
    let salve_sender_id: String?

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(salve_status, forKey: .salve_status)
        try c.encode(salve_sender_id, forKey: .salve_sender_id) // null limpa o remetente
    }

    enum Keys: String, CodingKey { case salve_status, salve_sender_id }
}

private struct AlertPayload: Encodable {
    let title: String
    let description: String
    let type: String
    let urgency_level: String
    let is_sos: Bool
    let latitude: Double?
    let longitude: Double?
    let user_id: String
    let user_name: String
    let status: String
    let notified_users: [String]
    let created_date: String
}

private struct StatusUpdate: Encodable { let status: String }

struct SupabaseSalveRepository: SalveRepository {
    let client: SupabaseClient

    func contacts(userID: String) async throws -> [SOSContact] {
        let me = userID.lowercased()
        let rows: [Lossy<FriendRow>] = try await client.from("friends").select()
            .eq("status", value: "accepted")
            .or("user_id.eq.\(me),friend_id.eq.\(me)")
            .execute().value
        let relations = rows.compactMap(\.value)
        let pairs: [(FriendRow, String)] = relations.compactMap { row in
            guard let rowID = row.id, !rowID.isEmpty else { return nil }
            let other = (row.user_id?.lowercased() == me) ? row.friend_id : row.user_id
            guard let other, !other.isEmpty else { return nil }
            return (row, other.lowercased())
        }
        guard !pairs.isEmpty else { return [] }
        let profiles: [ContactProfile] = (try? await client.from("profiles").select("id, full_name, avatar_url")
            .in("id", values: Array(Set(pairs.map(\.1)))).execute().value) ?? []
        let byID = Dictionary(profiles.compactMap { p in p.id.map { ($0.lowercased(), p) } }, uniquingKeysWith: { first, _ in first })
        // Uma pessoa pode aparecer nas duas direções da amizade: fica uma só.
        var seen = Set<String>()
        return pairs.compactMap { row, other in
            guard seen.insert(other).inserted else { return nil }
            return SOSContact(
                relationID: row.id ?? other, contactID: other,
                name: byID[other]?.full_name ?? "Usuário sem nome", avatarURL: byID[other]?.avatar_url,
                status: SOSContact.Status(rawValue: row.salve_status ?? "none") ?? .none,
                senderID: row.salve_sender_id)
        }
    }

    /// Atualiza as duas direções da amizade (como `SOSDetails.jsx`).
    func setStatus(_ status: SOSContact.Status, senderID: String?, userID: String, contactID: String) async throws {
        let payload = SalveUpdate(salve_status: status.rawValue, salve_sender_id: senderID)
        try await client.from("friends").update(payload).eq("user_id", value: userID).eq("friend_id", value: contactID).execute()
        try await client.from("friends").update(payload).eq("user_id", value: contactID).eq("friend_id", value: userID).execute()
    }

    func alerts() async throws -> [SafetyAlert] {
        let rows: [Lossy<SafetyAlert>] = try await client.from("alerts").select().eq("status", value: "active")
            .order("created_date", ascending: false).limit(100).execute().value
        return rows.compactMap(\.value)
    }

    func create(level: SOSLevel, description: String, latitude: Double?, longitude: Double?,
                user: (id: String, name: String), notified: [String]) async throws {
        let payload = AlertPayload(
            title: level.alertTitle, description: description, type: level.alertType, urgency_level: level.urgency.rawValue,
            is_sos: level.isSOS, latitude: latitude, longitude: longitude, user_id: user.id, user_name: user.name,
            status: "active", notified_users: notified, created_date: ISO8601DateFormatter().string(from: Date()))
        try await client.from("alerts").insert(payload).execute()
    }

    func resolve(alertID: String) async throws {
        try await client.from("alerts").update(StatusUpdate(status: "resolved")).eq("id", value: alertID).execute()
    }
}
