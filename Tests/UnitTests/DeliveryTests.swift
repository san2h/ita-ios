import CoreLocation
import XCTest
@testable import Itacare

private final class FakeDelivery: DeliveryRepository, @unchecked Sendable {
    var courier = CourierProfile(isCourier: true, vehicle: .bike)
    var current: Delivery?
    var open: [Delivery] = []
    var finalState: Delivery?
    var acceptResult = true
    var calls: [String] = []
    var lastDistance: Int?

    func courierProfile(userID: String) async throws -> CourierProfile { courier }
    func registerCourier(userID: String, vehicle: CourierVehicle) async throws { calls.append("register:\(vehicle.rawValue)") }
    func activeDelivery(userID: String) async throws -> Delivery? { current }
    func delivery(id: String) async throws -> Delivery? { finalState }
    func pending(excluding userID: String) async throws -> [Delivery] { open }
    func create(_ draft: DeliveryDraft, clientID: String) async throws { calls.append("create") }
    func accept(id: String, driverID: String) async throws -> Bool { calls.append("accept"); return acceptResult }
    func markArrived(id: String, driverID: String) async throws { calls.append("arrived") }
    func confirmPickup(id: String, clientID: String) async throws { calls.append("pickup") }
    func complete(id: String, driverID: String, distanceMeters: Int?) async throws { calls.append("complete"); lastDistance = distanceMeters }
    func cancel(id: String) async throws { calls.append("cancel") }
    func rate(id: String, clientID: String, stars: Int) async throws { calls.append("rate:\(stars)") }
}

private final class XPRecorder: XPAwarding, @unchecked Sendable {
    var calls: [(String, String?)] = []
    func award(action: String, reference: String?) async -> XPAward {
        calls.append((action, reference))
        return XPAward(awarded: true, amount: 100)
    }
}

private func delivery(status: DeliveryStatus, client: String = "client", driver: String? = "driver") -> Delivery {
    Delivery(id: "d1", clientID: client, driverID: driver, description: "Chave", originAddress: "A", destAddress: "B",
             originLat: -14.2788, originLng: -38.9961, destLat: -14.2829, destLng: -38.9921, status: status)
}

final class DeliveryModelTests: XCTestCase {
    func testStatusParsing() {
        XCTAssertEqual(DeliveryStatus.parse("in_transit"), .inTransit)
        XCTAssertEqual(DeliveryStatus.parse("cancelled"), .canceled)
        XCTAssertEqual(DeliveryStatus.parse("canceled"), .canceled)
        XCTAssertEqual(DeliveryStatus.parse("???"), .unknown)
        XCTAssertTrue(DeliveryStatus.accepted.isCancelable)
        XCTAssertFalse(DeliveryStatus.inTransit.isCancelable)
        XCTAssertFalse(DeliveryStatus.completed.isActive)
    }

    func testDecodingIsLenient() throws {
        let json = #"{"id":5,"client_id":"ABC","driver_id":null,"description":"Docs","origin_address":"X","dest_address":"Y","origin_lat":"-14.27","origin_lng":-38.99,"dest_lat":null,"status":"pending"}"#
        let d = try JSONDecoder().decode(Delivery.self, from: Data(json.utf8))
        XCTAssertEqual(d.id, "5")
        XCTAssertEqual(d.clientID, "abc")
        XCTAssertNil(d.driverID)
        XCTAssertNotNil(d.origin)
        XCTAssertNil(d.destination)
        XCTAssertNil(d.routeMeters)
        XCTAssertThrowsError(try JSONDecoder().decode(Delivery.self, from: Data(#"{"description":"sem id"}"#.utf8)))
    }

    func testRouteMetersAndInvalidCoordinates() {
        XCTAssertEqual(delivery(status: .pending).routeMeters ?? 0, 650, accuracy: 60)
        var bad = delivery(status: .pending)
        bad.originLat = 400
        XCTAssertNil(bad.origin)
    }

    func testDraftNeedsDescriptionAndBothAddresses() {
        var draft = DeliveryDraft()
        XCTAssertFalse(draft.isValid)
        draft.description = "Chave"
        draft.origin = DeliveryPlace(address: "A", latitude: 1, longitude: 1)
        XCTAssertFalse(draft.isValid)
        draft.destination = DeliveryPlace(address: "  ", latitude: 1, longitude: 1)
        XCTAssertFalse(draft.isValid)
        draft.destination?.address = "B"
        XCTAssertTrue(draft.isValid)
    }

    func testArrivalRule() {
        let pickup = CLLocationCoordinate2D(latitude: -14.2788, longitude: -38.9961)
        XCTAssertEqual(DeliveryRules.checkArrival(driver: nil, pickup: pickup), .noLocation)
        XCTAssertEqual(DeliveryRules.checkArrival(driver: pickup, pickup: nil), .noPickupPoint)
        XCTAssertEqual(DeliveryRules.checkArrival(driver: CLLocationCoordinate2D(latitude: -14.2790, longitude: -38.9962), pickup: pickup), .ok)
        if case .tooFar(let meters) = DeliveryRules.checkArrival(driver: CLLocationCoordinate2D(latitude: -14.2829, longitude: -38.9921), pickup: pickup) {
            XCTAssertGreaterThan(meters, 250)
        } else { XCTFail("deveria estar longe") }
    }
}

@MainActor
final class DeliveryViewModelTests: XCTestCase {
    func testDriverCannotArriveWithoutGPS() async {
        let repo = FakeDelivery()
        repo.current = delivery(status: .accepted)
        let model = DeliveryViewModel(repository: repo, xp: XPRecorder())
        await model.load(userID: "driver")
        await model.arrived(at: nil, userID: "driver")
        XCTAssertFalse(repo.calls.contains("arrived"))
        XCTAssertNotNil(model.notice)
        model.notice = nil
        await model.arrived(at: CLLocationCoordinate2D(latitude: -14.2788, longitude: -38.9961), userID: "driver")
        XCTAssertTrue(repo.calls.contains("arrived"))
    }

    func testOnlyDriverCompletesAndXPUsesDeliveryID() async {
        let repo = FakeDelivery()
        let xp = XPRecorder()
        repo.current = delivery(status: .inTransit)
        let model = DeliveryViewModel(repository: repo, xp: xp)
        await model.load(userID: "client")
        await model.complete(userID: "client")
        XCTAssertTrue(repo.calls.isEmpty)
        await model.complete(userID: "driver")
        XCTAssertEqual(repo.calls, ["complete"])
        XCTAssertNotNil(repo.lastDistance)
        XCTAssertEqual(xp.calls.first?.0, "DELIVERY_COMPLETE")
        XCTAssertEqual(xp.calls.first?.1, "d1")
    }

    func testClientConfirmsPickupOnlyWhenArrived() async {
        let repo = FakeDelivery()
        repo.current = delivery(status: .accepted)
        let model = DeliveryViewModel(repository: repo, xp: XPRecorder())
        await model.load(userID: "client")
        await model.confirmPickup(userID: "client")
        XCTAssertTrue(repo.calls.isEmpty)
        repo.current = delivery(status: .arrived)
        await model.load(userID: "client")
        await model.confirmPickup(userID: "client")
        XCTAssertEqual(repo.calls, ["pickup"])
    }

    func testAcceptLostRaceShowsNotice() async {
        let repo = FakeDelivery()
        repo.open = [delivery(status: .pending, client: "other", driver: nil)]
        repo.acceptResult = false
        let model = DeliveryViewModel(repository: repo, xp: XPRecorder())
        await model.load(userID: "me")
        XCTAssertEqual(model.pending.count, 1)
        await model.accept(model.pending[0], userID: "me")
        XCTAssertEqual(model.notice, "Outro entregador já pegou este pedido.")
    }

    func testPendingHiddenForNonCourier() async {
        let repo = FakeDelivery()
        repo.courier = .notRegistered
        repo.open = [delivery(status: .pending, client: "other", driver: nil)]
        let model = DeliveryViewModel(repository: repo, xp: XPRecorder())
        await model.load(userID: "me")
        XCTAssertTrue(model.pending.isEmpty)
        await model.accept(repo.open[0], userID: "me")
        XCTAssertFalse(repo.calls.contains("accept"))
    }

    func testRegistrationNeedsTerms() async {
        let repo = FakeDelivery()
        repo.courier = .notRegistered
        let model = DeliveryViewModel(repository: repo, xp: XPRecorder())
        model.vehicleChoice = .bike
        await model.registerCourier(userID: "me")
        XCTAssertTrue(repo.calls.isEmpty)
        model.acceptedTerms = true
        await model.registerCourier(userID: "me")
        XCTAssertEqual(repo.calls, ["register:bike"])
        XCTAssertTrue(model.courier.isCourier)
    }

    func testClientIsAskedToRateAfterCompletion() async {
        let repo = FakeDelivery()
        repo.current = delivery(status: .inTransit)
        let model = DeliveryViewModel(repository: repo, xp: XPRecorder())
        await model.load(userID: "client")
        repo.current = nil
        repo.finalState = delivery(status: .completed)
        await model.load(userID: "client")
        XCTAssertNotNil(model.ratingTarget)
        await model.rate(stars: 4, userID: "client")
        XCTAssertEqual(repo.calls, ["rate:4"])
        XCTAssertNil(model.ratingTarget)
    }

    func testChatRouteNamesTheOtherParty() async {
        let repo = FakeDelivery()
        repo.current = delivery(status: .accepted)
        let model = DeliveryViewModel(repository: repo, xp: XPRecorder())
        await model.load(userID: "client")
        XCTAssertEqual(model.chatRoute(userID: "client")?.counterpartID, "driver")
        XCTAssertEqual(model.chatRoute(userID: "driver")?.counterpartID, "client")
        XCTAssertEqual(model.chatRoute(userID: "client")?.kind, .delivery)
        repo.current = delivery(status: .pending, driver: nil)
        await model.load(userID: "client")
        XCTAssertNil(model.chatRoute(userID: "client"))
    }
}
