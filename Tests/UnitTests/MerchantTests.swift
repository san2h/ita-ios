import CoreLocation
import XCTest
@testable import Itacare

final class MerchantDecodingTests: XCTestCase {
    private func decode(_ json: String) throws -> Merchant {
        try JSONDecoder().decode(Merchant.self, from: Data(json.utf8))
    }

    func testDecodesFullRow() throws {
        let m = try decode("""
        {"id":"abc","name":"Café do Farol","category":"Café","address":"Rua 1","latitude":-14.28,"longitude":-38.99,
         "is_partner":true,"image_url":"logos/farol.png"}
        """)
        XCTAssertEqual(m.id, "abc")
        XCTAssertEqual(m.name, "Café do Farol")
        XCTAssertTrue(m.isPartner)
        XCTAssertEqual(m.latitude, -14.28)
        XCTAssertEqual(m.imageURL, "logos/farol.png")
    }

    func testNumericIDAndStringCoordinatesAreAccepted() throws {
        let m = try decode(#"{"id":7,"name":"X","latitude":"-14,28","longitude":"-38.99"}"#)
        XCTAssertEqual(m.id, "7")
        XCTAssertEqual(m.latitude, -14.28)
        XCTAssertEqual(m.longitude, -38.99)
    }

    func testMissingOptionalFieldsDoNotFail() throws {
        let m = try decode(#"{"id":"1"}"#)
        XCTAssertEqual(m.name, "")
        XCTAssertFalse(m.isPartner)
        XCTAssertNil(m.category)
        XCTAssertNil(m.coordinate)
    }

    func testWrongTypesBecomeNilInsteadOfFailing() throws {
        let m = try decode(#"{"id":"1","name":"X","category":42,"is_partner":"sim","latitude":{}}"#)
        XCTAssertNil(m.category)
        XCTAssertFalse(m.isPartner)
        XCTAssertNil(m.latitude)
    }

    func testLossyArrayDropsOnlyTheInvalidRow() throws {
        let json = #"[{"id":"a","name":"Bom"},{"name":"sem id"},{"id":"c","name":"Outro"}]"#
        let rows = try JSONDecoder().decode([LossyMerchant].self, from: Data(json.utf8))
        XCTAssertEqual(rows.compactMap(\.value).map(\.id), ["a", "c"])
    }

    func testCoordinateIgnoresMissingAndZero() {
        XCTAssertNil(Merchant(id: "1", name: "A").coordinate)
        XCTAssertNil(Merchant(id: "1", name: "A", latitude: 0, longitude: -38.9).coordinate)
        XCTAssertNotNil(Merchant(id: "1", name: "A", latitude: -14.2, longitude: -38.9).coordinate)
    }

    func testEncodeDecodeRoundTripKeepsData() throws {
        let original = Merchant(id: "9", name: "Loja", category: "Mercados", address: "Rua",
                                latitude: -14.2, longitude: -38.9, isPartner: true, logoURL: "a.png")
        let data = try JSONEncoder().encode(original)
        XCTAssertEqual(try JSONDecoder().decode(Merchant.self, from: data), original)
    }

    func testWebPageFollowsHandleOpenDetails() {
        XCTAssertEqual(Merchant(id: "5", name: "A", category: "Praias").webPageURL?.path, "/place/5")
        XCTAssertEqual(Merchant(id: "5", name: "A", category: "Cultura").webPageURL?.path, "/place/5")
        XCTAssertEqual(Merchant(id: "5", name: "A", category: "Café").webPageURL?.path, "/merchant/5")
    }
}

final class MerchantImageTests: XCTestCase {
    private let bucket = "https://jjdrudvqkfqbvayhyfrh.supabase.co/storage/v1/object/public/merchants/"

    func testRelativePathGetsBucketPrefix() {
        XCTAssertEqual(MerchantImage.url(from: ["logos/a.png"])?.absoluteString, bucket + "logos/a.png")
    }

    func testAbsoluteURLIsKept() {
        XCTAssertEqual(MerchantImage.url(from: ["https://cdn.x.com/a.png"])?.absoluteString, "https://cdn.x.com/a.png")
    }

    func testCandidateOrderAndEmptyValuesAreSkipped() {
        // image_url vazio e logo_url ausente → cai em `logo`.
        let url = MerchantImage.url(from: ["", nil, "logo.png", "avatar.png", "imagem.png"])
        XCTAssertEqual(url?.absoluteString, bucket + "logo.png")
    }

    func testNoCandidatesReturnsNil() {
        XCTAssertNil(MerchantImage.url(from: [nil, "  ", ""]))
    }

    func testSpacesAndAccentsAreEncodedLikeEncodeURI() {
        XCTAssertEqual(MerchantImage.url(from: ["logos/café 1.png"])?.absoluteString, bucket + "logos/caf%C3%A9%201.png")
    }

    func testAlreadyEncodedPathIsNotDoubleEncoded() {
        XCTAssertEqual(MerchantImage.url(from: ["logos/a%20b.png"])?.absoluteString, bucket + "logos/a%20b.png")
    }

    func testLeadingSlashDoesNotDuplicate() {
        XCTAssertEqual(MerchantImage.url(from: ["/logos/a.png"])?.absoluteString, bucket + "logos/a.png")
    }
}

final class MerchantFilterTests: XCTestCase {
    private let merchants = [
        Merchant(id: "1", name: "Pizza do Zé", category: "Pizzarias"),
        Merchant(id: "2", name: "Açaí da Praia", category: "Açaí"),
        Merchant(id: "3", name: "Café Central", category: "Café"),
        Merchant(id: "4", name: "Sem categoria"),
    ]

    func testAllCategoryReturnsEverything() {
        XCTAssertEqual(MerchantFilter.apply(to: merchants, search: "", category: "Todos").count, 4)
    }

    func testCategoryFilterMatchesCategory() {
        let result = MerchantFilter.apply(to: merchants, search: "", category: "Pizzarias")
        XCTAssertEqual(result.map(\.id), ["1"])
    }

    func testSearchTextOverridesSelectedCategory() {
        // Como no web: com texto digitado, a categoria selecionada é ignorada.
        let result = MerchantFilter.apply(to: merchants, search: "café", category: "Pizzarias")
        XCTAssertEqual(result.map(\.id), ["3"])
    }

    func testSearchMatchesNameOrCategoryIgnoringCaseAndAccents() {
        XCTAssertEqual(MerchantFilter.apply(to: merchants, search: "ACAI", category: "Todos").map(\.id), ["2"])
        XCTAssertEqual(MerchantFilter.apply(to: merchants, search: "zé", category: "Todos").map(\.id), ["1"])
    }

    func testBlankSearchIsIgnored() {
        XCTAssertEqual(MerchantFilter.apply(to: merchants, search: "   ", category: "Todos").count, 4)
    }

    func testFourteenChipsLikeWeb() {
        XCTAssertEqual(MerchantFilter.chips.count, 14)
        XCTAssertEqual(MerchantFilter.chips.first?.id, "Todos")
    }
}

final class DistanceFormatterTests: XCTestCase {
    func testMetersRoundToTens() {
        XCTAssertEqual(DistanceFormatter.text(meters: 347), "350 m")
        XCTAssertEqual(DistanceFormatter.text(meters: 40), "40 m")
    }

    func testKilometersUseCommaDecimal() {
        XCTAssertEqual(DistanceFormatter.text(meters: 1234), "1,2 km")
    }

    func testLongDistancesHaveNoDecimals() {
        XCTAssertEqual(DistanceFormatter.text(meters: 12_000), "12 km")
    }
}

final class MerchantCacheTests: XCTestCase {
    private func tempURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathComponent("merchants.json")
    }

    func testMissingFileReturnsEmpty() {
        XCTAssertTrue(MerchantCache(fileURL: tempURL()).load().isEmpty)
    }

    func testSaveThenLoad() {
        let cache = MerchantCache(fileURL: tempURL())
        let items = [Merchant(id: "1", name: "A", latitude: -14.2, longitude: -38.9), Merchant(id: "2", name: "B")]
        cache.save(items)
        XCTAssertEqual(cache.load(), items)
    }

    func testCorruptFileReturnsEmpty() throws {
        let url = tempURL()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("isto não é json".utf8).write(to: url)
        XCTAssertTrue(MerchantCache(fileURL: url).load().isEmpty)
    }
}

final class MerchantCategoryRuleTests: XCTestCase {
    func testLargePinRuleForMerchant() {
        XCTAssertTrue(Merchant(id: "1", name: "A", category: "Praias").usesLargePin)
        XCTAssertTrue(Merchant(id: "1", name: "A", category: "Café", isPartner: true).usesLargePin)
        XCTAssertFalse(Merchant(id: "1", name: "A", category: "Café").usesLargePin)
    }
}
