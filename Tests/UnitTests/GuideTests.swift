import XCTest
@testable import Itacare

final class ActionParserTests: XCTestCase {
    func testParsesAllThreeTags() {
        let parts = ActionParser.parse("Veja [MAP:Restaurantes|Ver no mapa] e [PREVIEW:/events|Agenda] ou [NAV:/premium|Premium].")
        XCTAssertEqual(parts, [
            .text("Veja "),
            .action(.map(category: "Restaurantes", label: "Ver no mapa")),
            .text(" e "),
            .action(.preview(path: "/events", label: "Agenda")),
            .text(" ou "),
            .action(.nav(path: "/premium", label: "Premium")),
            .text("."),
        ])
    }

    func testAcceptsFullWidthBar() {
        let parts = ActionParser.parse("[MAP:Praias｜Ver praias]")
        XCTAssertEqual(parts, [.action(.map(category: "Praias", label: "Ver praias"))])
    }

    func testIgnoresZeroWidthCharactersInsideTags() {
        let zw = "\u{200B}", zwj = "\u{200D}", bom = "\u{FEFF}"
        let parts = ActionParser.parse("Oi [M\(zw)AP:Café\(zwj)|Ver\(bom) cafés]")
        XCTAssertEqual(parts, [.text("Oi "), .action(.map(category: "Café", label: "Ver cafés"))])
    }

    func testTextWithoutTagsIsOnePart() {
        XCTAssertEqual(ActionParser.parse("Só texto."), [.text("Só texto.")])
        XCTAssertEqual(ActionParser.parse(""), [])
    }

    func testUnknownTagsStayAsText() {
        let parts = ActionParser.parse("[OPEN:/x|Abrir]")
        XCTAssertEqual(parts, [.text("[OPEN:/x|Abrir]")])
    }

    func testPlainTextDropsTags() {
        XCTAssertEqual(ActionParser.plainText("Vá [MAP:Praias|Mapa] agora"), "Vá  agora")
    }

    func testPatternsAreExactlyTheWebOnes() {
        // Regra intocável do CLAUDE.md: qualquer mudança aqui quebra o contrato com o app web.
        XCTAssertEqual(ActionParser.tagPattern, #"\[(PREVIEW|NAV|MAP):([^|\]｜]+)[|｜]([^\]]+)\]"#)
        XCTAssertEqual(ActionParser.invisibleCharactersPattern, #"[\u200B-\u200D\uFEFF]"#)
    }
}

final class SpeechTextCleanerTests: XCTestCase {
    func testRemovesTagsMarkdownAndEmojis() {
        let text = "**Olá** 👋 veja [Site](https://x.com) [MAP:Praias|Mapa] _agora_ #já"
        XCTAssertEqual(SpeechTextCleaner.clean(text), "Olá veja Site agora já")
    }

    func testCapsLength() {
        XCTAssertEqual(SpeechTextCleaner.clean(String(repeating: "a", count: 4000)).count, SpeechTextCleaner.maxCharacters)
    }
}

final class AgentRouterTests: XCTestCase {
    func testClassification() {
        XCTAssertEqual(AgentRouter.classify("Como estão as ondas hoje?"), .surf)
        XCTAssertEqual(AgentRouter.classify("Onde comer moqueca?"), .gastronomia)
        XCTAssertEqual(AgentRouter.classify("Tem pousada barata?"), .hospedagem)
        XCTAssertEqual(AgentRouter.classify("Quais eventos tem hoje?"), .eventos)
        XCTAssertEqual(AgentRouter.classify("Preciso de uma carona"), .servicos)
        XCTAssertEqual(AgentRouter.classify("Vai chover amanhã?"), .clima)
        XCTAssertEqual(AgentRouter.classify("Qual a melhor cachoeira?"), .turismo)
        XCTAssertEqual(AgentRouter.classify("Como funciona o clube?"), .app)
        XCTAssertEqual(AgentRouter.classify("Me conte a história de Itacaré"), .geral)
    }

    func testSurfWinsOverBeachAndIgnoresAccents() {
        XCTAssertEqual(AgentRouter.classify("Qual praia tem as melhores ONDAS?"), .surf)
        XCTAssertEqual(AgentRouter.classify("condições do mar"), .surf)
    }
}

final class GuideSystemPromptTests: XCTestCase {
    func testPromptIsAsciiAndListsRoutes() {
        let text = GuideSystemPrompt.text
        XCTAssertTrue(text.unicodeScalars.allSatisfy { $0 == "\n" || $0 == "\t" || (0x20...0x7E).contains($0.value) })
        for path in AppRoute.llmAllowedPaths.keys { XCTAssertTrue(text.contains(path), path) }
        XCTAssertTrue(text.contains("[MAP:categoria|Texto]"))
        XCTAssertTrue(text.contains("CONDICOES ATUAIS DO MAR"))
    }

    func testAsciiOnlyStripsAccentsAndEmojis() {
        XCTAssertEqual(GuideSystemPrompt.asciiOnly("Ação 👋 Itacaré — ok"), "Acao Itacare ok")
    }
}

final class GuideActionRouterTests: XCTestCase {
    func testMapCategoryMatchesChipIgnoringAccents() {
        XCTAssertEqual(GuideActionRouter.outcome(for: .map(category: "Acai", label: "")), .showTab(.map, mapCategory: "Açaí"))
        XCTAssertEqual(GuideActionRouter.outcome(for: .map(category: "cafés", label: "")), .showTab(.map, mapCategory: "Cafés"))
        XCTAssertEqual(GuideActionRouter.outcome(for: .map(category: "Inventada", label: "")), .showTab(.map, mapCategory: nil))
    }

    func testRoutesOutsideTheWhitelistAreIgnored() {
        XCTAssertEqual(GuideActionRouter.outcome(for: .nav(path: "/admin", label: "")), .ignored)
        XCTAssertEqual(GuideActionRouter.outcome(for: .preview(path: "https://evil.com", label: "")), .ignored)
    }

    func testKnownRoutes() {
        XCTAssertEqual(GuideActionRouter.outcome(for: .nav(path: "/premium", label: "")), .showTab(.premium, mapCategory: nil))
        XCTAssertEqual(GuideActionRouter.outcome(for: .preview(path: "/explore", label: "")), .showTab(.map, mapCategory: nil))
        XCTAssertEqual(GuideActionRouter.outcome(for: .nav(path: "/events", label: "")),
                       .openWeb(URL(string: "https://app.maisitacare.io/events")!))
    }
}

final class GuideContextTextTests: XCTestCase {
    func testTermsDropStopWordsAndAccents() {
        XCTAssertEqual(GuideContextText.extractTerms("Onde comer moqueca na Ribeira?"), ["comer", "moqueca", "ribeira"])
    }

    func testClassifyTopics() {
        XCTAssertTrue(GuideContextText.classify("tem show hoje?").topics.contains(.events))
        XCTAssertTrue(GuideContextText.classify("quanto custa alugar casa").topics.contains(.rentals))
        XCTAssertEqual(GuideContextText.classify("bom dia").topics, [.merchants, .places])
    }

    func testMerchantCategories() {
        XCTAssertTrue(GuideContextText.merchantCategories(for: "onde almoço?").contains("Restaurante"))
        XCTAssertTrue(GuideContextText.merchantCategories(for: "farmácia aberta").contains("Farmácia"))
        XCTAssertTrue(GuideContextText.merchantCategories(for: "história").isEmpty)
    }

    func testLimitKeepsWholeLines() {
        let blocks = ["# A\n" + String(repeating: "x", count: 5000), "# B\n- linha 1\n- linha 2\n" + String(repeating: "y", count: 4000)]
        let result = GuideContextText.limit(blocks)
        XCTAssertLessThanOrEqual(result.count, GuideContextText.maxTotalChars)
        XCTAssertTrue(result.contains("# B"))
        XCTAssertTrue(result.contains("- linha 2"))
    }

    func testFormatMerchant() {
        let record: GuideRecord = [
            "name": .string("Casa Exemplo"), "category": .string("Restaurante"),
            "address": .string("Rua X, 1"), "is_partner": .bool(true),
            "latitude": .double(-14.27), "longitude": .string("-38.99"),
        ]
        let text = GuideContextText.formatMerchant(record)
        XCTAssertTrue(text.hasPrefix("- Casa Exemplo | Categoria: Restaurante"))
        XCTAssertTrue(text.contains("Endereço: Rua X, 1"))
        XCTAssertTrue(text.contains("Parceiro VIP do app"))
        XCTAssertTrue(text.contains("GPS: -14.27, -38.99"))
    }
}

final class WeatherServiceTests: XCTestCase {
    func testCardinalDirections() {
        XCTAssertEqual(OpenMeteoWeatherService.cardinal(0), "N")
        XCTAssertEqual(OpenMeteoWeatherService.cardinal(135), "SE")
        XCTAssertEqual(OpenMeteoWeatherService.cardinal(359), "N")
    }

    func testHourIndexUsesLocationOffset() {
        // 2026-11-28 15:30 UTC com offset -3h = 12:30 local.
        let now = Date(timeIntervalSince1970: 1_795_879_800)
        let times = ["2026-11-28T11:00", "2026-11-28T12:00", "2026-11-28T13:00"]
        XCTAssertEqual(OpenMeteoWeatherService.hourIndex(times: times, offsetSeconds: -10_800, now: now), 1)
    }

    func testBuildForecastAggregatesByDay() {
        let marine = OpenMeteoWeatherService.MarineResponse.Hourly(
            time: ["2026-11-28T00:00", "2026-11-28T01:00", "2026-11-29T00:00"],
            wave_height: [1.0, 2.0, 1.5], wave_period: nil,
            swell_wave_direction: [135, 135, 90], swell_wave_period: [10, 12, 9])
        let weather = OpenMeteoWeatherService.ForecastResponse.Hourly(
            time: marine.time, temperature_2m: [26, 27, 25], weather_code: [0, 0, 61],
            wind_speed_10m: [6, 8, 12], wind_direction_10m: [45, 45, 180])
        let now = Date(timeIntervalSince1970: 1_795_879_800)
        let days = OpenMeteoWeatherService.buildForecast(marine: marine, weather: weather, offsetSeconds: -10_800, now: now)

        XCTAssertEqual(days.count, 2)
        XCTAssertEqual(days[0].offset, 0)
        XCTAssertEqual(days[0].waveAverage, 1.5)
        XCTAssertEqual(days[0].waveMax, 2.0)
        XCTAssertEqual(days[0].periodAverage, 11)
        XCTAssertEqual(days[0].swellDirection, "SE")
        XCTAssertEqual(days[0].windDirection, "NE")
        XCTAssertEqual(days[1].offset, 1)
        XCTAssertEqual(days[1].condition, "Chuvoso")
    }

    func testSelectDaysByQuestion() {
        let days = (0..<7).map { SeaDayForecast(date: "d\($0)", weekday: "x", offset: $0) }
        XCTAssertEqual(OpenMeteoWeatherService.selectDays(days, question: "como está o mar?").count, 1)
        XCTAssertEqual(OpenMeteoWeatherService.selectDays(days, question: "e amanhã?").count, 2)
        XCTAssertEqual(OpenMeteoWeatherService.selectDays(days, question: "fim de semana").count, 7)
    }
}

final class SpeechOutputTests: XCTestCase {
    func testRawPCMIsWrappedAsWAV() {
        let pcm = Data(repeating: 0x12, count: 100)
        let wrapped = GuideSpeechOutput.playableData(from: pcm)
        XCTAssertEqual(Array(wrapped.prefix(4)), Array("RIFF".utf8))
        XCTAssertEqual(wrapped.count, 44 + 100)
    }

    func testKnownContainersAreUntouched() {
        let mp3 = Data([0x49, 0x44, 0x33, 0x04] + [UInt8](repeating: 0, count: 20))
        XCTAssertEqual(GuideSpeechOutput.playableData(from: mp3), mp3)
    }
}

// MARK: - ViewModel

final class MockGuideLLM: GuideLLMServicing, @unchecked Sendable {
    var result: Result<String, Error> = .success("ok")
    private(set) var calls: [(messages: [GuideWireMessage], agent: GuideAgent)] = []

    func complete(messages: [GuideWireMessage], agent: GuideAgent) async throws -> String {
        calls.append((messages, agent))
        return try result.get()
    }
}

struct StaticContext: GuideContextProviding {
    var text = "CTX"
    func context(agent: GuideAgent, question: String) async -> String { text }
}

@MainActor
final class GuideChatViewModelTests: XCTestCase {
    private func waitUntilIdle(_ model: GuideChatViewModel) async {
        for _ in 0..<200 where model.isLoading { try? await Task.sleep(nanoseconds: 10_000_000) }
    }

    func testSendAppendsAnswerAndSendsSystemPlusHistory() async {
        let llm = MockGuideLLM()
        llm.result = .success("Resposta [MAP:Praias|Mapa]")
        let model = GuideChatViewModel(llm: llm, context: StaticContext())

        model.send("Quais praias são boas para surfar?")
        XCTAssertTrue(model.isLoading)
        await waitUntilIdle(model)

        XCTAssertEqual(model.messages.count, 3) // saudação, pergunta, resposta
        XCTAssertEqual(model.messages.last?.text, "Resposta [MAP:Praias|Mapa]")
        let call = llm.calls[0]
        XCTAssertEqual(call.agent, .surf)
        XCTAssertEqual(call.messages.first?.role, "system")
        XCTAssertTrue(call.messages[0].content.hasSuffix("CTX"))
        XCTAssertEqual(call.messages.dropFirst().map(\.role), ["user"]) // saudação fica de fora
    }

    func testHistoryKeepsOnlyLastSix() async {
        let llm = MockGuideLLM()
        let model = GuideChatViewModel(llm: llm, context: StaticContext())
        for i in 1...5 {
            model.send("pergunta \(i)")
            await waitUntilIdle(model)
        }
        let sent = llm.calls.last!.messages.dropFirst()
        XCTAssertEqual(sent.count, GuideChatViewModel.historyLimit)
        XCTAssertEqual(sent.last?.content, "pergunta 5")
    }

    func testFailureShowsErrorAndRetryRecovers() async {
        let llm = MockGuideLLM()
        llm.result = .failure(GuideLLMError.timeout)
        let model = GuideChatViewModel(llm: llm, context: StaticContext())

        model.send("oi")
        await waitUntilIdle(model)
        XCTAssertEqual(model.messages.last?.isError, true)
        XCTAssertEqual(model.messages.last?.text, GuideLLMError.timeout.userMessage)

        llm.result = .success("agora foi")
        model.retry()
        await waitUntilIdle(model)
        XCTAssertEqual(model.messages.last?.text, "agora foi")
        XCTAssertEqual(model.messages.filter { $0.role == .user }.count, 1)
        XCTAssertFalse(model.messages.contains { $0.isError })
    }

    func testFollowUpKeepsPreviousAgent() async {
        let llm = MockGuideLLM()
        let model = GuideChatViewModel(llm: llm, context: StaticContext())
        model.send("Como estão as ondas?")
        await waitUntilIdle(model)
        model.send("E amanhã?")
        await waitUntilIdle(model)
        XCTAssertEqual(llm.calls.map { $0.agent }, [.surf, .surf])
    }

    func testEmptyInputAndBusyAreIgnored() {
        let model = GuideChatViewModel(llm: MockGuideLLM(), context: StaticContext())
        model.send("   ")
        XCTAssertEqual(model.messages.count, 1)
        model.send("oi")
        model.send("outra")
        XCTAssertEqual(model.messages.filter { $0.role == .user }.count, 1)
    }

    func testResetRestoresWelcome() async {
        let model = GuideChatViewModel(llm: MockGuideLLM(), context: StaticContext())
        model.send("oi")
        await waitUntilIdle(model)
        model.reset()
        XCTAssertTrue(model.showsSuggestions)
        XCTAssertFalse(model.isLoading)
    }
}

@MainActor
final class AIConsentStoreTests: XCTestCase {
    func testGrantAndRevoke() {
        let defaults = UserDefaults(suiteName: "consent-test-\(UUID().uuidString)")!
        let store = AIConsentStore(defaults: defaults)
        XCTAssertFalse(store.isGranted)
        store.grant()
        XCTAssertTrue(AIConsentStore(defaults: defaults).isGranted)
        store.revoke()
        XCTAssertFalse(AIConsentStore(defaults: defaults).isGranted)
    }

    func testOlderVersionAsksAgain() {
        let defaults = UserDefaults(suiteName: "consent-test-\(UUID().uuidString)")!
        defaults.set(0, forKey: "aiConsentVersion")
        XCTAssertFalse(AIConsentStore(defaults: defaults).isGranted)
    }
}
