import Foundation
import Supabase

protocol DeliveryRepository: Sendable {
    func courierProfile(userID: String) async throws -> CourierProfile
    func registerCourier(userID: String, vehicle: CourierVehicle) async throws
    /// Entrega em andamento em que sou cliente ou entregador.
    func activeDelivery(userID: String) async throws -> Delivery?
    func delivery(id: String) async throws -> Delivery?
    func pending(excluding userID: String) async throws -> [Delivery]
    func create(_ draft: DeliveryDraft, clientID: String) async throws
    /// `false` se outro entregador já pegou (a atualização só vale enquanto estiver `pending`).
    func accept(id: String, driverID: String) async throws -> Bool
    func markArrived(id: String, driverID: String) async throws
    func confirmPickup(id: String, clientID: String) async throws
    func complete(id: String, driverID: String, distanceMeters: Int?) async throws
    func cancel(id: String) async throws
    func rate(id: String, clientID: String, stars: Int) async throws
}

private struct CourierRow: Decodable {
    let is_courier: Bool?
    let vehicle_type: String?

    enum CodingKeys: String, CodingKey { case is_courier, vehicle_type }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        is_courier = c.lenientBool(.is_courier)
        vehicle_type = c.lenientString(.vehicle_type)
    }
}

private struct ProfileName: Decodable {
    let id: String?
    let full_name: String?
}

private struct NewDelivery: Encodable {
    let client_id: String
    let description: String
    let origin_address: String
    let dest_address: String
    let origin_lat: Double
    let origin_lng: Double
    let dest_lat: Double
    let dest_lng: Double
    var status = "pending"
}

private struct CourierUpdate: Encodable {
    var is_courier = true
    let vehicle_type: String
}

private struct StatusUpdate: Encodable {
    let status: String
    var driver_id: String?
    var pickup_time: String?
    var dropoff_time: String?
    var distance_meters: Int?

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(status, forKey: .status)
        try c.encodeIfPresent(driver_id, forKey: .driver_id)
        try c.encodeIfPresent(pickup_time, forKey: .pickup_time)
        try c.encodeIfPresent(dropoff_time, forKey: .dropoff_time)
        try c.encodeIfPresent(distance_meters, forKey: .distance_meters)
    }

    enum Keys: String, CodingKey { case status, driver_id, pickup_time, dropoff_time, distance_meters }
}

private struct RatingUpdate: Encodable { let rating: Int }

struct SupabaseDeliveryRepository: DeliveryRepository {
    let client: SupabaseClient

    func courierProfile(userID: String) async throws -> CourierProfile {
        let rows: [CourierRow] = try await client.from("profiles").select("is_courier, vehicle_type")
            .eq("id", value: userID.lowercased()).limit(1).execute().value
        guard let row = rows.first else { return .notRegistered }
        return CourierProfile(isCourier: row.is_courier ?? false, vehicle: CourierVehicle(rawValue: row.vehicle_type ?? "") ?? .moto)
    }

    func registerCourier(userID: String, vehicle: CourierVehicle) async throws {
        try await client.from("profiles").update(CourierUpdate(vehicle_type: vehicle.rawValue))
            .eq("id", value: userID.lowercased()).execute()
    }

    func activeDelivery(userID: String) async throws -> Delivery? {
        let me = userID.lowercased()
        let rows: [Lossy<Delivery>] = try await client.from("deliveries").select()
            .or("client_id.eq.\(me),driver_id.eq.\(me)")
            .in("status", values: ["pending", "accepted", "arrived", "in_transit"])
            .order("created_at", ascending: false).limit(1).execute().value
        guard let delivery = rows.compactMap(\.value).first else { return nil }
        return await withNames([delivery]).first
    }

    func delivery(id: String) async throws -> Delivery? {
        let rows: [Lossy<Delivery>] = try await client.from("deliveries").select().eq("id", value: id).limit(1).execute().value
        guard let delivery = rows.compactMap(\.value).first else { return nil }
        return await withNames([delivery]).first
    }

    func pending(excluding userID: String) async throws -> [Delivery] {
        let rows: [Lossy<Delivery>] = try await client.from("deliveries").select()
            .eq("status", value: "pending").neq("client_id", value: userID.lowercased())
            .order("created_at", ascending: false).limit(50).execute().value
        return await withNames(rows.compactMap(\.value))
    }

    func create(_ draft: DeliveryDraft, clientID: String) async throws {
        guard let origin = draft.origin, let destination = draft.destination else { throw DeliveryError.missingPoint }
        try await client.from("deliveries").insert(NewDelivery(
            client_id: clientID.lowercased(), description: draft.description.trimmed,
            origin_address: origin.address.trimmed, dest_address: destination.address.trimmed,
            origin_lat: origin.latitude, origin_lng: origin.longitude,
            dest_lat: destination.latitude, dest_lng: destination.longitude)).execute()
    }

    func accept(id: String, driverID: String) async throws -> Bool {
        let rows: [Lossy<Delivery>] = try await client.from("deliveries")
            .update(StatusUpdate(status: "accepted", driver_id: driverID.lowercased()))
            .eq("id", value: id).eq("status", value: "pending").select().execute().value
        return !rows.isEmpty
    }

    func markArrived(id: String, driverID: String) async throws {
        try await client.from("deliveries").update(StatusUpdate(status: "arrived"))
            .eq("id", value: id).eq("driver_id", value: driverID.lowercased()).eq("status", value: "accepted").execute()
    }

    func confirmPickup(id: String, clientID: String) async throws {
        try await client.from("deliveries")
            .update(StatusUpdate(status: "in_transit", pickup_time: ISO8601DateFormatter().string(from: Date())))
            .eq("id", value: id).eq("client_id", value: clientID.lowercased()).eq("status", value: "arrived").execute()
    }

    func complete(id: String, driverID: String, distanceMeters: Int?) async throws {
        try await client.from("deliveries")
            .update(StatusUpdate(status: "completed", dropoff_time: ISO8601DateFormatter().string(from: Date()), distance_meters: distanceMeters))
            .eq("id", value: id).eq("driver_id", value: driverID.lowercased()).eq("status", value: "in_transit").execute()
    }

    func cancel(id: String) async throws {
        try await client.from("deliveries").update(StatusUpdate(status: "canceled")).eq("id", value: id)
            .in("status", values: ["pending", "accepted", "arrived"]).execute()
    }

    func rate(id: String, clientID: String, stars: Int) async throws {
        try await client.from("deliveries").update(RatingUpdate(rating: min(max(stars, 1), 5)))
            .eq("id", value: id).eq("client_id", value: clientID.lowercased()).execute()
    }

    private func withNames(_ deliveries: [Delivery]) async -> [Delivery] {
        let ids = Array(Set(deliveries.flatMap { [$0.clientID] + ($0.driverID.map { [$0] } ?? []) }))
        guard !ids.isEmpty,
              let rows: [ProfileName] = try? await client.from("profiles").select("id, full_name").in("id", values: ids).execute().value
        else { return deliveries }
        let names = Dictionary(rows.compactMap { row in row.id.map { ($0.lowercased(), row.full_name ?? "") } }, uniquingKeysWith: { first, _ in first })
        return deliveries.map { item in
            var copy = item
            if let name = names[item.clientID], !name.isEmpty { copy.clientName = name }
            if let driver = item.driverID, let name = names[driver], !name.isEmpty { copy.driverName = name }
            return copy
        }
    }
}

enum DeliveryError: Error { case missingPoint }
