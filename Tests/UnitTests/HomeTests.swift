import XCTest
@testable import Itacare

final class TideCalculatorTests: XCTestCase {
    private func bahia(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0) -> Date {
        TideCalculator.calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    func testStaticTableIsUsedInItsPeriod() {
        let events = TideCalculator.events(on: bahia(2026, 7, 25))
        XCTAssertEqual(events.map(\.time), ["00:55", "07:06", "13:37", "19:45"])
        XCTAssertEqual(events.map(\.isHigh), [true, false, true, false])
        XCTAssertEqual(events[0].level, 1.6)
    }

    func testStaticTableDoesNotApplyToOtherYears() {
        // O web ignora o ano; aqui a tábua de 2026 não vale para 2027.
        let events = TideCalculator.events(on: bahia(2027, 7, 25))
        XCTAssertNotEqual(events.map(\.time), ["00:55", "07:06", "13:37", "19:45"])
    }

    func testHarmonicEventsAlternateAndAreAboutSixHoursApart() {
        let events = TideCalculator.harmonicEvents(on: bahia(2026, 11, 28))
        XCTAssertTrue((3...5).contains(events.count), "esperado 3–5 extremos no dia, veio \(events.count)")
        for pair in zip(events, events.dropFirst()) {
            XCTAssertNotEqual(pair.0.isHigh, pair.1.isHigh)
            let hours = pair.1.date.timeIntervalSince(pair.0.date) / 3600
            XCTAssertTrue((5...7.5).contains(hours), "intervalo \(hours) h")
        }
        for event in events { XCTAssertTrue((0.0...2.5).contains(event.level)) }
    }

    func testStateBetweenLowAndHigh() {
        // 25/07/2026: baixa 07:06 (0.6) → alta 13:37 (1.7). Às 10:20 está enchendo, perto do meio.
        let state = TideCalculator.state(at: bahia(2026, 7, 25, 10, 20))
        XCTAssertEqual(state?.direction, .rising)
        XCTAssertEqual(state?.nextTime, "13:37")
        XCTAssertEqual(state?.nextHeight, 1.7)
        XCTAssertTrue((30...70).contains(state?.percent ?? -1))
    }

    func testStateFalling() {
        // alta 13:37 (1.7) → baixa 19:45 (0.7): às 16:30 está secando.
        let state = TideCalculator.state(at: bahia(2026, 7, 25, 16, 30))
        XCTAssertEqual(state?.direction, .falling)
        XCTAssertEqual(state?.statusName, "Secando")
        XCTAssertEqual(state?.nextTime, "19:45")
    }

    func testStateWithoutEventsIsNil() {
        XCTAssertNil(TideCalculator.state(from: [], now: Date()))
    }

    func testCurrentHeightComesFromPercent() {
        func height(_ percent: Int) -> Double {
            TideState(direction: .rising, nextTime: "00:00", nextHeight: 1, percent: percent).currentHeight
        }
        XCTAssertEqual(height(0), 0.1, accuracy: 0.001)
        XCTAssertEqual(height(50), 1.2, accuracy: 0.001)
        XCTAssertEqual(height(100), 2.3, accuracy: 0.001)
    }
}

final class DateParsingTests: XCTestCase {
    func testPostgresTimestampWithMicroseconds() {
        let date = DateParsing.parse("2026-11-28T03:40:54.123456+00:00")
        XCTAssertEqual(date?.timeIntervalSince1970 ?? 0, 1_795_837_254.123, accuracy: 0.01)
    }

    func testPlainFormats() {
        XCTAssertNotNil(DateParsing.parse("2026-11-28T03:40:54Z"))
        XCTAssertNotNil(DateParsing.parse("2026-11-28T03:40:54"))
        XCTAssertNotNil(DateParsing.parse("2026-11-28"))
        XCTAssertNil(DateParsing.parse("ontem"))
        XCTAssertNil(DateParsing.parse(nil))
        XCTAssertNil(DateParsing.parse("  "))
    }
}

final class PromotionTests: XCTestCase {
    private func decode(_ json: String) throws -> Promotion {
        try JSONDecoder().decode(Promotion.self, from: Data(json.utf8))
    }

    func testDecodesMerchantObjectAndLenientTypes() throws {
        let promo = try decode("""
        {"id": 7, "title": "Oferta", "description": null, "duration_hours": "6", "promo_type": "push_general",
         "created_at": "2026-11-28T03:40:54.123456+00:00", "merchants": {"name": "Loja X"}, "discount_value": 15}
        """)
        XCTAssertEqual(promo.id, "7")
        XCTAssertEqual(promo.merchantName, "Loja X")
        XCTAssertEqual(promo.durationHours, 6)
        XCTAssertEqual(promo.discountValue, "15")
        XCTAssertTrue(promo.isUrgentAlert)
    }

    func testDecodesMerchantAsArray() throws {
        let promo = try decode(#"{"id": "a", "title": "T", "merchants": [{"name": "Loja Y"}]}"#)
        XCTAssertEqual(promo.merchantName, "Loja Y")
    }

    func testMissingIdFailsButLossyArraySurvives() throws {
        XCTAssertThrowsError(try decode(#"{"title": "sem id"}"#))
        let list = try JSONDecoder().decode([Lossy<Promotion>].self,
                                            from: Data(#"[{"title":"ruim"},{"id":"1","title":"ok"}]"#.utf8))
        XCTAssertEqual(list.compactMap(\.value).map(\.id), ["1"])
    }

    func testUrgentAlertExpiresAfterDuration() {
        let created = Date(timeIntervalSince1970: 1_000_000)
        let alert = Promotion(id: "1", title: "A", promoType: "push_general", createdAt: created, durationHours: 2)
        XCTAssertFalse(alert.isExpired(at: created.addingTimeInterval(3_600)))
        XCTAssertTrue(alert.isExpired(at: created.addingTimeInterval(7_200)))
        // sem duração, alertas valem 24 h (como no web)
        let defaultAlert = Promotion(id: "2", title: "B", promoType: "push_general", createdAt: created)
        XCTAssertEqual(defaultAlert.expirationDate, created.addingTimeInterval(24 * 3_600))
        // promoção normal sem end_time nunca expira
        XCTAssertNil(Promotion(id: "3", title: "C", createdAt: created).expirationDate)
    }

    func testCountdownAndRelativeTexts() {
        let now = Date(timeIntervalSince1970: 0)
        XCTAssertEqual(Promotion.countdownText(until: now.addingTimeInterval(2 * 3_600 + 5 * 60 + 9), now: now), "2h 05m 09s")
        XCTAssertEqual(Promotion.countdownText(until: now.addingTimeInterval(-1), now: now), "Expirado")
        XCTAssertEqual(Promotion.relativeEndText(now.addingTimeInterval(35 * 60), now: now), "em 35 min")
        XCTAssertEqual(Promotion.relativeEndText(now.addingTimeInterval(3 * 3_600), now: now), "em 3h")
        XCTAssertEqual(Promotion.relativeEndText(now.addingTimeInterval(50 * 3_600), now: now), "em 2 dias")
        XCTAssertEqual(Promotion.relativeEndText(now.addingTimeInterval(-60), now: now), "Expirado")
    }

    func testRedeemerIsOffByDefault() async {
        let redeemer = UnavailablePromoRedeemer()
        XCTAssertFalse(redeemer.isAvailable)
        do {
            try await redeemer.redeem(promotion: Promotion(id: "1", title: "A"), amount: 1)
            XCTFail("deveria falhar")
        } catch {
            XCTAssertEqual(error as? PromoRedeemError, .notAvailable)
        }
    }
}

final class NewsAndEventsTests: XCTestCase {
    func testNewsDecodingUsesCreatedDateFallback() throws {
        let news = try JSONDecoder().decode(NewsArticle.self,
            from: Data(#"{"id": 3, "title": "N", "category": "policial", "created_date": "2026-11-27"}"#.utf8))
        XCTAssertEqual(news.id, "3")
        XCTAssertNotNil(news.createdAt)
    }

    func testCategoryFilterValues() {
        XCTAssertNil(NewsCategory.all.filterValue)
        XCTAssertEqual(NewsCategory.historias.filterValue, "historias")
        XCTAssertEqual(NewsCategory.allCases.count, 5)
    }

    func testEventBadge() throws {
        let event = try JSONDecoder().decode(CityEvent.self,
            from: Data(#"{"id": "e", "title": "Show", "date": "2026-12-05"}"#.utf8))
        XCTAssertEqual(event.badge?.day, "5")
        XCTAssertEqual(event.badge?.month, "dez")
        XCTAssertNil(CityEvent(id: "x", title: "Sem data").badge)
    }

    func testAgendaSortsByDayThenTimeAndLimits() {
        let events = [
            CityEvent(id: "c", title: "C", dateText: "2026-12-26", time: "10:00"),
            CityEvent(id: "b", title: "B", dateText: "2026-12-25", time: "20:00"),
            CityEvent(id: "a", title: "A", dateText: "2026-12-25", time: "09:00"),
        ]
        XCTAssertEqual(CityEvent.agenda(events).map(\.id), ["a", "b", "c"])
        XCTAssertEqual(CityEvent.agenda(events, limit: 2).map(\.id), ["a", "b"])
    }

    func testDefaultBannerPrefersTitleOverCategory() {
        func asset(_ title: String, _ category: String? = nil) -> String { CityEvent(id: "x", title: title, category: category).bannerAsset }
        XCTAssertEqual(asset("Festival Gastronômico", "show"), "ev-gastro")
        XCTAssertEqual(asset("Feira de artesanato"), "ev-feira")
        XCTAssertEqual(asset("Réveillon na praia", "show"), "ev-festival")
        XCTAssertEqual(asset("Campeonato na Tiririca"), "ev-esportivo")
        XCTAssertEqual(asset("Oficina", "workshop"), "ev-cultural")
        XCTAssertEqual(asset("Banda local", "show"), "ev-show")
        XCTAssertEqual(asset("Encontro"), "ev-festival")
    }
}

@MainActor
final class QuickActionsTests: XCTestCase {
    func testAllSectionsAppearInWebOrderPlusPremiumExtras() {
        XCTAssertEqual(QuickAction.all.map(\.id), [
            "atitude", "events", "games", "surf", "delivery", "marketplace", "rides", "community", "loyalty",
            "services", "clubs", "salve", "rentals",
        ])
    }

    func testPremiumTabsMatchTheWebTabs() {
        let tabs = QuickAction.all.compactMap(\.premiumTab)
        XCTAssertEqual(Set(tabs), ["marketplace", "rides", "delivery", "services", "clubs", "surf", "salve", "rentals"])
    }

    func testSectionsWithoutScreenAreComingSoon() {
        let comingSoon = QuickAction.all.filter { !$0.isAvailable }.map(\.id)
        XCTAssertEqual(comingSoon, ["community"])
    }

    func testShortcutsKeepLimitsAndCatalogOrder() {
        XCTAssertEqual(HomeShortcutsStore.sanitized(nil), HomeShortcutsStore.standard)
        XCTAssertEqual(HomeShortcutsStore.sanitized(["rides", "atitude", "rides", "inexistente"]), ["atitude", "rides"])
        XCTAssertEqual(HomeShortcutsStore.sanitized(["rides"]), HomeShortcutsStore.standard)
        XCTAssertEqual(HomeShortcutsStore.sanitized(["community", "rides"]), HomeShortcutsStore.standard)
    }

    func testTogglingShortcutsPersistsAndRespectsLimits() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "shortcuts-tests"))
        defaults.removePersistentDomain(forName: "shortcuts-tests")
        let store = HomeShortcutsStore(defaults: defaults)
        XCTAssertNil(store.toggle("surf"))
        XCTAssertTrue(HomeShortcutsStore(defaults: defaults).ids.contains("surf"))
        XCTAssertNil(store.toggle("loyalty"))
        XCTAssertNotNil(store.toggle("clubs"), "o nono atalho não entra")
        while store.ids.count > HomeShortcutsStore.minimum { XCTAssertNil(store.toggle(store.ids[0])) }
        XCTAssertNotNil(store.toggle(store.ids[0]), "não fica com menos de dois")
        store.restore()
        XCTAssertEqual(store.ids, HomeShortcutsStore.standard)
    }

    func testGridHasNoUnevenLastRow() {
        XCTAssertEqual([2, 3, 4, 5, 6, 7, 8].map(QuickActionsGrid.columns(for:)), [2, 3, 4, 3, 3, 4, 4])
    }

    func testRestrictionMatchesWeb() {
        let open = QuickAction.all.filter { !$0.isRestricted }.map(\.id)
        XCTAssertEqual(open, ["atitude", "events", "games", "loyalty"])
    }
}

@MainActor
final class WeatherCardTests: XCTestCase {
    func testWindColorAndUnits() {
        XCTAssertEqual(WeatherCardView.kmh(knots: 6), 11)
        XCTAssertEqual(WeatherCardView.windColor(8), 0x059669)
        XCTAssertEqual(WeatherCardView.windColor(9), 0xCA8A04)
        XCTAssertEqual(WeatherCardView.windColor(26), 0xDC2626)
        XCTAssertEqual(WeatherCardView.number(1.25), "1,2")
    }

    func testWaveBlendInterpolatesAndClamps() {
        XCTAssertEqual(WaveShape.blend(for: 0.2).fraction, 0)
        XCTAssertEqual(WaveShape.blend(for: 5).index, 2)
        XCTAssertEqual(WaveShape.blend(for: 5).fraction, 1, accuracy: 0.001)
        let middle = WaveShape.blend(for: 1.25)
        XCTAssertEqual(middle.index, 1)
        XCTAssertEqual(middle.fraction, 0.5, accuracy: 0.001)
        // Onda maior = crista mais alta (y menor).
        XCTAssertLessThan(WaveShape.crest(height: 2)[4].y, WaveShape.crest(height: 0.5)[4].y)
    }

    func testSVGPathReadsLinesCurvesAndClose() {
        let box = SVGPath.parse("M 10 20 L 30 20 L 30 40 Z").boundingRect
        XCTAssertEqual(box, CGRect(x: 10, y: 20, width: 20, height: 20))
        XCTAssertFalse(SVGPath.parse("M 0 0 C 1 1, 2 2, 3 0").isEmpty)
    }

    func testConditionBadges() {
        XCTAssertNil(TemperatureBadge.badge(for: "Ensolarado").symbol)
        XCTAssertTrue(TemperatureBadge.badge(for: "Parcialmente nublado").isSunny)
        XCTAssertEqual(TemperatureBadge.badge(for: "Chuva fraca").symbol, "cloud.rain.fill")
        XCTAssertEqual(TemperatureBadge.badge(for: "Trovoadas").symbol, "cloud.bolt.fill")
    }

    func testFirstNameForGreeting() {
        XCTAssertEqual(SessionStore.firstName(from: "  Marina Souza "), "Marina")
        XCTAssertNil(SessionStore.firstName(from: "   "))
        XCTAssertNil(SessionStore.firstName(from: nil))
    }
}

private struct StubContent: HomeContentRepository {
    var failEvents = false
    var failNews = false
    func topAd() async throws -> Promotion? { nil }
    func activePromotions() async throws -> [Promotion] { [Promotion(id: "p", title: "P")] }
    func discountAlerts() async throws -> [Promotion] { [] }
    func news(category: NewsCategory) async throws -> [NewsArticle] {
        if failNews { throw URLError(.notConnectedToInternet) }
        return [NewsArticle(id: category.rawValue, title: "N")]
    }
    func upcomingEvents() async throws -> [CityEvent] {
        if failEvents { throw URLError(.notConnectedToInternet) }
        return [CityEvent(id: "e", title: "E")]
    }
}

private struct StubWeather: WeatherServicing {
    func current() async -> SeaConditions? { nil }
    func forecast(days: Int) async -> [SeaDayForecast] { [] }
}

@MainActor
final class HomeViewModelTests: XCTestCase {
    private func makeModel(content: StubContent = StubContent(), repo: MockMerchantRepository = MockMerchantRepository()) -> HomeViewModel {
        HomeViewModel(content: content, merchants: repo, weather: StubWeather())
    }

    func testFeaturedPartnersAreSortedPartnersOnlyUpToTen() {
        let merchants = (0..<14).map { Merchant(id: "\($0)", name: String(format: "Loja %02d", 13 - $0), isPartner: $0 % 2 == 0) }
            + [Merchant(id: "x", name: "Aaa não parceiro")]
        let result = HomeViewModel.featuredPartners(from: merchants)
        XCTAssertEqual(result.count, 7)
        XCTAssertTrue(result.allSatisfy(\.isPartner))
        XCTAssertEqual(result.map(\.name), result.map(\.name).sorted())
        let many = (0..<30).map { Merchant(id: "\($0)", name: "L\($0)", isPartner: true) }
        XCTAssertEqual(HomeViewModel.featuredPartners(from: many).count, HomeViewModel.partnerLimit)
    }

    func testSectionsLoadIndependently() async {
        let repo = MockMerchantRepository()
        repo.result = .success([Merchant(id: "1", name: "Parceiro", isPartner: true)])
        let model = makeModel(content: StubContent(failEvents: true), repo: repo)
        await model.load()

        XCTAssertEqual(model.promotions.value?.count, 1)
        XCTAssertEqual(model.partners.value?.map(\.name), ["Parceiro"])
        XCTAssertNil(model.events.value)             // falhou, mas...
        XCTAssertNotNil(model.news.value)            // ...o resto carregou
        XCTAssertFalse(model.isLoadingConditions)
    }

    func testPartnersKeepCacheWhenNetworkFails() async {
        struct Boom: Error {}
        let repo = MockMerchantRepository()
        repo.cached = [Merchant(id: "1", name: "Do cache", isPartner: true)]
        repo.result = .failure(Boom())
        let model = makeModel(repo: repo)
        await model.load()
        XCTAssertEqual(model.partners.value?.map(\.name), ["Do cache"])
    }

    func testPartnersFailedWithoutCache() async {
        struct Boom: Error {}
        let repo = MockMerchantRepository()
        repo.result = .failure(Boom())
        let model = makeModel(repo: repo)
        await model.load()
        XCTAssertNil(model.partners.value)
    }

    func testSelectingNewsCategoryReloadsNews() async {
        let model = makeModel()
        await model.load()
        await model.selectNewsCategory(.esportes)
        XCTAssertEqual(model.newsCategory, .esportes)
        XCTAssertEqual(model.news.value?.first?.id, "esportes")
    }
}
