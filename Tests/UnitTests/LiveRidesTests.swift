import CoreLocation
import XCTest
@testable import Itacare

@MainActor
private final class FakeChannel: LiveRidesChannel {
    var published: [LiveParticipant] = []
    var stopped = 0
    var left = 0
    var continuation: AsyncStream<[LiveParticipant]>.Continuation?

    func join(userID: String) async -> AsyncStream<[LiveParticipant]> {
        AsyncStream { self.continuation = $0 }
    }
    func publish(_ me: LiveParticipant) async { published.append(me) }
    func stopPublishing() async { stopped += 1 }
    func leave() async { left += 1 }
}

private final class RecordingXP: XPAwarding, @unchecked Sendable {
    private let lock = NSLock()
    private var _calls: [(String, String?)] = []
    var calls: [(String, String?)] { lock.lock(); defer { lock.unlock() }; return _calls }
    func award(action: String, reference: String?) async -> XPAward {
        lock.lock(); _calls.append((action, reference)); lock.unlock()
        return XPAward(awarded: true, amount: 50)
    }
}

final class ProximityTests: XCTestCase {
    func testLevels() {
        XCTAssertEqual(ProximityLevel.level(forMeters: 4), .arrived)
        XCTAssertEqual(ProximityLevel.level(forMeters: 10.4), .arrived)
        XCTAssertEqual(ProximityLevel.level(forMeters: 15), .within(20))
        XCTAssertEqual(ProximityLevel.level(forMeters: 45), .within(50))
        XCTAssertEqual(ProximityLevel.level(forMeters: 150), .within(150))
        XCTAssertNil(ProximityLevel.level(forMeters: 151))
    }

    func testTrackerFiresOnlyWhenLevelChanges() {
        var tracker = ProximityTracker()
        XCTAssertEqual(tracker.update(id: "a", meters: 140), .within(150))
        XCTAssertNil(tracker.update(id: "a", meters: 120))
        XCTAssertEqual(tracker.update(id: "a", meters: 45), .within(50))
        XCTAssertEqual(tracker.update(id: "b", meters: 45), .within(50))
    }

    func testArrivedSticksUntilFarAway() {
        var tracker = ProximityTracker()
        XCTAssertEqual(tracker.update(id: "a", meters: 5), .arrived)
        XCTAssertNil(tracker.update(id: "a", meters: 14))
        XCTAssertNil(tracker.update(id: "a", meters: 5))
        XCTAssertNil(tracker.update(id: "a", meters: 400))
        XCTAssertEqual(tracker.update(id: "a", meters: 100), .within(150))
    }

    func testHaversine() {
        let m = GeoMath.meters(fromLat: -14.2784, fromLng: -38.9957, toLat: -14.2784, toLng: -38.9947)
        XCTAssertEqual(m, 107.9, accuracy: 3)
    }

    func testParticipantValidationAndSanitizing() {
        XCTAssertFalse(LiveParticipant(userId: "x", name: "A", type: .driver, lat: 95, lng: 0).isValid)
        XCTAssertFalse(LiveParticipant(userId: "x", name: "A", type: .driver, lat: .nan, lng: 0).isValid)
        let long = LiveParticipant(userId: "ABC", name: String(repeating: "z", count: 100), type: .driver, lat: 1, lng: 1).sanitized
        XCTAssertEqual(long.userId, "abc")
        XCTAssertEqual(long.name.count, 40)
        XCTAssertEqual(LiveParticipant(userId: "a", name: "  ", type: .driver, lat: 1, lng: 1).sanitized.name, "Caroneiro")
    }

    func testPresenceJSONMatchesWebPayload() throws {
        let json = #"{"userId":"u1","name":"Ana","type":"passenger","lat":-14.27,"lng":-38.99}"#
        let p = try JSONDecoder().decode(LiveParticipant.self, from: Data(json.utf8))
        XCTAssertEqual(p.type, .passenger)
        XCTAssertThrowsError(try JSONDecoder().decode(LiveParticipant.self, from: Data(#"{"userId":"u","name":"x","type":"boat","lat":1,"lng":1}"#.utf8)))
    }
}

@MainActor
final class LiveRidesViewModelTests: XCTestCase {
    private func makeModel(channel: FakeChannel, xp: RecordingXP = RecordingXP(), blocked: Set<String> = [],
                           clock: @escaping () -> Date = Date.init) async -> LiveRidesViewModel {
        let defaults = UserDefaults(suiteName: "live-\(UUID().uuidString)")!
        let moderation = CommunityModeration(repository: SampleModerationRepository())
        let model = LiveRidesViewModel(channel: channel, xp: xp, moderation: moderation, defaults: defaults, now: clock)
        return model
    }

    func testCannotStartWithoutConsent() async {
        let channel = FakeChannel()
        let model = await makeModel(channel: channel)
        await model.start(mode: .driver, userID: "ME", name: "Eu")
        XCTAssertFalse(model.isActive)
    }

    func testNeverPublishesWithoutGPSFix() async {
        let channel = FakeChannel()
        let model = await makeModel(channel: channel)
        model.acceptConsent()
        await model.start(mode: .driver, userID: "ME", name: "Eu")
        XCTAssertTrue(model.isActive)
        XCTAssertTrue(channel.published.isEmpty)
        await model.locationUpdated(CLLocationCoordinate2D(latitude: -14.27, longitude: -38.99))
        XCTAssertEqual(channel.published.count, 1)
        XCTAssertEqual(channel.published.first?.userId, "me")
        XCTAssertEqual(channel.published.first?.type, .driver)
    }

    func testPublishIsThrottled() async {
        var time = Date(timeIntervalSince1970: 1000)
        let channel = FakeChannel()
        let model = await makeModel(channel: channel, clock: { time })
        model.acceptConsent()
        await model.start(mode: .passenger, userID: "me", name: "Eu")
        await model.locationUpdated(CLLocationCoordinate2D(latitude: 1, longitude: 1))
        time += 1
        await model.locationUpdated(CLLocationCoordinate2D(latitude: 1, longitude: 1.0001))
        XCTAssertEqual(channel.published.count, 1)
        time += 3
        await model.locationUpdated(CLLocationCoordinate2D(latitude: 1, longitude: 1.0002))
        XCTAssertEqual(channel.published.count, 2)
    }

    func testShowsOnlyOppositeRoleAndNotSelf() async throws {
        let channel = FakeChannel()
        let model = await makeModel(channel: channel)
        model.acceptConsent()
        await model.start(mode: .passenger, userID: "me", name: "Eu")
        channel.continuation?.yield([
            LiveParticipant(userId: "ME", name: "eu", type: .passenger, lat: 1, lng: 1),
            LiveParticipant(userId: "d1", name: "Dri", type: .driver, lat: 1, lng: 1),
            LiveParticipant(userId: "p2", name: "Outro passageiro", type: .passenger, lat: 1, lng: 1),
            LiveParticipant(userId: "bad", name: "Fora", type: .driver, lat: 500, lng: 1)
        ])
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(model.others.map(\.userId), ["d1"])
    }

    func testArrivalAwardsMeetRideOnce() async throws {
        let channel = FakeChannel()
        let xp = RecordingXP()
        let model = await makeModel(channel: channel, xp: xp)
        model.acceptConsent()
        await model.start(mode: .passenger, userID: "me", name: "Eu")
        await model.locationUpdated(CLLocationCoordinate2D(latitude: -14.2784, longitude: -38.9957))
        channel.continuation?.yield([LiveParticipant(userId: "D1", name: "Dri", type: .driver, lat: -14.27841, lng: -38.99571)])
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(model.banner?.isArrival, true)
        XCTAssertEqual(xp.calls.count, 1)
        XCTAssertEqual(xp.calls.first?.0, "MEET_RIDE")
        XCTAssertEqual(xp.calls.first?.1, "d1")
        await model.locationUpdated(CLLocationCoordinate2D(latitude: -14.27842, longitude: -38.99572))
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(xp.calls.count, 1)
    }

    func testCloseLeavesChannel() async {
        let channel = FakeChannel()
        let model = await makeModel(channel: channel)
        model.acceptConsent()
        await model.start(mode: .driver, userID: "me", name: "Eu")
        await model.close()
        XCTAssertEqual(channel.left, 1)
        XCTAssertFalse(model.isActive)
        XCTAssertTrue(model.others.isEmpty)
    }
}
