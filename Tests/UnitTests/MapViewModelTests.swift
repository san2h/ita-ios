import CoreLocation
import XCTest
@testable import Itacare

final class MockMerchantRepository: MerchantRepository {
    var cached: [Merchant] = []
    var result: Result<[Merchant], Error> = .success([])

    func cachedMerchants() -> [Merchant] { cached }
    func fetchMerchants() async throws -> [Merchant] { try result.get() }
}

@MainActor
final class MapViewModelTests: XCTestCase {
    struct Boom: Error {}

    private let near = Merchant(id: "near", name: "Perto", category: "Café", latitude: -14.2790, longitude: -38.9960)
    private let far = Merchant(id: "far", name: "Longe", category: "Café", latitude: -14.3000, longitude: -38.9500)
    private let noCoords = Merchant(id: "nc", name: "Sem local", category: "Café")

    func testLoadShowsFreshData() async {
        let repo = MockMerchantRepository()
        repo.result = .success([near, far])
        let model = MapViewModel(repository: repo)

        await model.load()

        XCTAssertEqual(model.merchants.count, 2)
        XCTAssertFalse(model.isLoading)
        XCTAssertFalse(model.isOffline)
        XCTAssertNil(model.loadError)
    }

    func testFailureWithCacheKeepsDataAndFlagsOffline() async {
        let repo = MockMerchantRepository()
        repo.cached = [near]
        repo.result = .failure(Boom())
        let model = MapViewModel(repository: repo)

        await model.load()

        XCTAssertEqual(model.merchants, [near])
        XCTAssertTrue(model.isOffline)
        XCTAssertNil(model.loadError)
    }

    func testFailureWithoutCacheShowsError() async {
        let repo = MockMerchantRepository()
        repo.result = .failure(Boom())
        let model = MapViewModel(repository: repo)

        await model.load()

        XCTAssertTrue(model.merchants.isEmpty)
        XCTAssertFalse(model.isOffline)
        XCTAssertNotNil(model.loadError)
    }

    func testCancellationIsNotAFailure() async {
        let repo = MockMerchantRepository()
        repo.cached = [near]
        repo.result = .failure(CancellationError())
        let model = MapViewModel(repository: repo)

        await model.load()

        XCTAssertFalse(model.isOffline)
        XCTAssertNil(model.loadError)
    }

    func testPinsExcludeMerchantsWithoutCoordinates() async {
        let repo = MockMerchantRepository()
        repo.result = .success([near, noCoords])
        let model = MapViewModel(repository: repo)
        await model.load()

        XCTAssertEqual(model.pins.map(\.id), ["near"])
        XCTAssertEqual(model.filtered.count, 2)
    }

    func testListIsSortedByDistanceWithUnknownLast() async {
        let repo = MockMerchantRepository()
        repo.result = .success([far, noCoords, near])
        let model = MapViewModel(repository: repo)
        await model.load()

        let user = CLLocation(latitude: -14.2784, longitude: -38.9957)
        let ids = model.listItems(from: user).map(\.id)

        XCTAssertEqual(ids, ["near", "far", "nc"])
    }

    func testListWithoutLocationIsSortedByName() async {
        let repo = MockMerchantRepository()
        repo.result = .success([far, near])
        let model = MapViewModel(repository: repo)
        await model.load()

        XCTAssertEqual(model.listItems(from: nil).map(\.id), ["far", "near"]) // Longe < Perto
    }

    func testPreselectionIsAppliedOnceAfterLoad() async {
        let repo = MockMerchantRepository()
        repo.result = .success([near, far])
        let model = MapViewModel(repository: repo, preselectID: "far")

        await model.load()
        XCTAssertEqual(model.selectedMerchant?.id, "far")

        model.selectedMerchant = nil
        await model.load()
        XCTAssertNil(model.selectedMerchant)
    }

    func testCategoryAndSearchFilterThroughModel() async {
        let repo = MockMerchantRepository()
        repo.result = .success([near, Merchant(id: "p", name: "Pizza", category: "Pizzarias", latitude: -14.2, longitude: -38.9)])
        let model = MapViewModel(repository: repo)
        await model.load()

        model.selectedCategory = "Pizzarias"
        XCTAssertEqual(model.filtered.map(\.id), ["p"])

        model.searchText = "perto"
        XCTAssertEqual(model.filtered.map(\.id), ["near"])
    }
}
