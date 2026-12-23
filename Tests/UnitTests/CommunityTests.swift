import XCTest
@testable import Itacare

private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    try JSONDecoder().decode(type, from: Data(json.utf8))
}

final class CommunityModelTests: XCTestCase {
    func testServiceProviderDecodingIsLenient() throws {
        let provider = try decode(ServiceProvider.self, #"{"id":7,"user_id":"ABC","name":"Beto","rating":"4.5","reviews_count":"3","photo_urls":["a","b"]}"#)
        XCTAssertEqual(provider.id, "7")
        XCTAssertEqual(provider.userID, "abc")
        XCTAssertEqual(provider.rating, 4.5, accuracy: 0.001)
        XCTAssertEqual(provider.reviewsCount, 3)
        XCTAssertEqual(provider.photoURLs, ["a", "b"])
        XCTAssertEqual(provider.ratingText, "4,5 (3)")
        let fresh = try decode(ServiceProvider.self, #"{"id":"1","user_id":"u","name":"N","photo_urls":null}"#)
        XCTAssertEqual(fresh.ratingText, "Novo")
        XCTAssertTrue(fresh.photoURLs.isEmpty)
        XCTAssertThrowsError(try decode(ServiceProvider.self, #"{"name":"sem id"}"#))
    }

    func testRideDecodingAndText() throws {
        let ride = try decode(Ride.self, #"{"id":"1","driver_id":"D","driver_name":"Ana","origin":"Itacaré","destination":"Ilhéus","date":"2026-12-05","time":"14:30:00","seats_available":3,"price_per_seat":"35.5"}"#)
        XCTAssertEqual(ride.whenText, "05/12 às 14:30")
        XCTAssertEqual(ride.seats, 3)
        XCTAssertEqual(ride.pricePerSeat, 35.5, accuracy: 0.001)
        XCTAssertTrue(ride.priceText.contains("35,50"))
        let free = Ride(id: "2", driverID: "d", origin: "A", destination: "B", date: "2026-12-05", time: "08:00")
        XCTAssertEqual(free.priceText, "Grátis")
    }

    func testRideDraftValidation() {
        var draft = RideDraft()
        XCTAssertFalse(draft.isValid)
        draft.origin = "Itacaré"; draft.destination = "Ilhéus"
        XCTAssertTrue(draft.isValid)
        XCTAssertEqual(draft.priceValue, 0)
        draft.price = "35,50"
        XCTAssertEqual(draft.priceValue ?? -1, 35.5, accuracy: 0.001)
        draft.price = "abc"
        XCTAssertFalse(draft.isValid)
    }

    func testProductDecodingAndTrade() throws {
        let product = try decode(MarketProduct.self, #"{"id":"1","seller_id":"S","title":"Prancha","price":850,"type":"troca","condition":"seminovo"}"#)
        XCTAssertTrue(product.isTrade)
        XCTAssertEqual(product.priceText, "Troca")
        XCTAssertEqual(product.conditionText, "Seminovo")
        var draft = MarketProductDraft()
        draft.title = "Violão"
        XCTAssertFalse(draft.isValid)
        draft.price = "100"
        XCTAssertTrue(draft.isValid)
        draft.price = ""; draft.type = "troca"
        XCTAssertTrue(draft.isValid)
    }

    func testRentalDecodingUsesImageURLAsFallbackCover() throws {
        let rental = try decode(Rental.self, #"{"id":"1","host_id":"H","title":"Chalé","price_per_night":"380","max_guests":5,"bedrooms":2,"beds":1,"bathrooms":1,"image_url":"https://x/c.jpg","amenities":["Wi-Fi"]}"#)
        XCTAssertEqual(rental.coverURL, "https://x/c.jpg")
        XCTAssertEqual(rental.amenities, ["Wi-Fi"])
        XCTAssertEqual(rental.summaryText, "5 hóspedes · 2 quartos · 1 cama · 1 banheiro")
        XCTAssertTrue(rental.priceText.contains("380"))
        XCTAssertEqual(RentalDraft(rental).price, "380")
    }

    func testThreadMessageDecoding() throws {
        let message = try decode(ThreadMessage.self, #"{"id":"1","sender_id":"ABC","receiver_id":"DEF","content":"oi","image_url":null,"created_at":"2026-11-28T10:00:00.123456+00:00"}"#)
        XCTAssertEqual(message.senderID, "abc")
        XCTAssertEqual(message.receiverID, "def")
        XCTAssertNotNil(message.createdAt)
    }

    func testAlertDecodingAndVisibility() throws {
        let alert = try decode(SafetyAlert.self, #"{"id":"1","user_id":"A","title":"S.O.S","urgency_level":"critical","is_sos":true,"latitude":"-14.28","longitude":-38.99,"notified_users":["B","C"]}"#)
        XCTAssertEqual(alert.urgency, .critical)
        XCTAssertTrue(alert.isSOS)
        XCTAssertEqual(alert.latitude ?? 0, -14.28, accuracy: 0.001)
        XCTAssertTrue(alert.isVisible(to: "a"))
        XCTAssertTrue(alert.isVisible(to: "C"))
        XCTAssertFalse(alert.isVisible(to: "z"))
    }

    func testSOSLevelsMatchTheWebValues() {
        XCTAssertEqual(SOSLevel.critical.alertTitle, "S.O.S CRÍTICO")
        XCTAssertEqual(SOSLevel.critical.urgency, .critical)
        XCTAssertEqual(SOSLevel.danger.alertType, "other")
        XCTAssertTrue(SOSLevel.danger.isSOS)
        XCTAssertEqual(SOSLevel.help.alertType, "stuck_car")
        XCTAssertFalse(SOSLevel.help.isSOS)
    }

    func testListingKindsAndReportTypes() {
        XCTAssertEqual(ListingKind.service.messagesTable, "service_messages")
        XCTAssertEqual(ListingKind.ride.threadColumn, "ride_id")
        XCTAssertEqual(ListingKind.product.messagesTable, "marketplace_messages")
        XCTAssertEqual(ListingKind.rental.threadColumn, "rental_id")
        XCTAssertTrue(ListingKind.service.supportsImages)
        XCTAssertFalse(ListingKind.ride.supportsImages)
        XCTAssertEqual(ReportTarget.listing(.rental, id: "1", ownerID: "o").type, "rental")
        XCTAssertEqual(ReportTarget.threadMessage(.ride, id: "1", authorID: "a").type, "ride_message")
        XCTAssertEqual(ReportTarget.threadMessage(.ride, id: "1", authorID: "a").reportedUserID, "a")
        XCTAssertEqual(ReportTarget.alert(id: "9", ownerID: "o").type, "alert")
    }

    func testSOSContactInviteDirection() {
        let incoming = SOSContact(relationID: "1", contactID: "x", name: "X", status: .pending, senderID: "X")
        XCTAssertTrue(incoming.isIncomingInvite(me: "me"))
        XCTAssertFalse(incoming.isOutgoingInvite(me: "me"))
        let outgoing = SOSContact(relationID: "2", contactID: "x", name: "X", status: .pending, senderID: "ME")
        XCTAssertTrue(outgoing.isOutgoingInvite(me: "me"))
    }
}

// MARK: Mocks

private final class MockModerationRepo: ModerationRepository, @unchecked Sendable {
    var blocked: Set<String> = []
    var reports: [ReportTarget] = []
    func blockedUserIDs(userID: String) async throws -> Set<String> { blocked }
    func block(userID: String, blockedID: String) async throws { blocked.insert(blockedID) }
    func unblock(userID: String, blockedID: String) async throws { blocked.remove(blockedID) }
    func report(userID: String, target: ReportTarget, reason: ReportReason) async throws { reports.append(target) }
}

private final class MockThreads: ThreadRepository, @unchecked Sendable {
    var stored: [ThreadMessage] = []
    var sent: [(receiver: String?, content: String, image: String?)] = []
    var fail = false
    func messages(kind: ListingKind, threadID: String, userID: String) async throws -> [ThreadMessage] { stored }
    func send(kind: ListingKind, threadID: String, senderID: String, receiverID: String?, content: String, imageURL: String?) async throws {
        if fail { throw ClubError.clubFull }
        sent.append((receiverID, content, imageURL))
    }
}

private struct StubXP: XPAwarding {
    func award(action: String, reference: String?) async -> XPAward { XPAward(awarded: true, amount: 10) }
}

private final class RecordingXP: XPAwarding, @unchecked Sendable {
    var actions: [String] = []
    func award(action: String, reference: String?) async -> XPAward { actions.append(action); return XPAward(awarded: true, amount: 10) }
}

private struct NoUpload: MediaUploading {
    func upload(jpeg: Data, folder: String) async throws -> String { "https://x/\(folder).jpg" }
}

private final class MockServices: ServicesRepository, @unchecked Sendable {
    var list: [ServiceProvider] = []
    var reviews = 0
    var saved: [(ServiceDraft, [String], String?)] = []
    func providers() async throws -> [ServiceProvider] { list }
    func save(_ draft: ServiceDraft, photoURLs: [String], userID: String, editingID: String?) async throws { saved.append((draft, photoURLs, editingID)) }
    func delete(id: String) async throws {}
    var mine: [ServiceReview] = []
    var done: Set<String> = []
    var edited: [String] = []
    func review(providerID: String, userID: String, userName: String, rating: Int, comment: String, editingID: String?) async throws {
        if let editingID { edited.append(editingID) } else { reviews += 1; mine = [ServiceReview(id: "rv", providerID: providerID, rating: rating)] }
    }
    func myReviews(userID: String) async throws -> [ServiceReview] { mine }
    func completedProviderIDs(userID: String) async throws -> Set<String> { done }
}

private final class MockCompletion: ServiceCompleting, @unchecked Sendable {
    var current: ServiceAttendance?
    var marks: [String?] = []
    func latest(providerID: String, clientID: String) async throws -> ServiceAttendance? { current }
    func markDone(providerID: String, clientID: String?) async throws {
        marks.append(clientID)
        current = ServiceAttendance(clientConfirmed: true, providerConfirmed: current != nil, isDone: current != nil)
    }
}

private final class MockRides: RidesRepository, @unchecked Sendable {
    var list: [Ride] = []
    func openRides() async throws -> [Ride] { list }
    func create(_ draft: RideDraft, driverID: String, driverName: String) async throws -> String? { "new" }
    func close(id: String) async throws {}
}

private final class MockMarket: MarketRepository, @unchecked Sendable {
    var list: [MarketProduct] = []
    var created = 0
    func products() async throws -> [MarketProduct] { list }
    func create(_ draft: MarketProductDraft, imageURL: String?, sellerID: String, sellerName: String) async throws { created += 1 }
    func delete(id: String) async throws {}
}

private final class MockSalve: SalveRepository, @unchecked Sendable {
    var people: [SOSContact] = []
    var alertList: [SafetyAlert] = []
    var statuses: [(SOSContact.Status, String?)] = []
    var created: [(SOSLevel, String, [String], Double?)] = []
    func contacts(userID: String) async throws -> [SOSContact] { people }
    func setStatus(_ status: SOSContact.Status, senderID: String?, userID: String, contactID: String) async throws { statuses.append((status, senderID)) }
    func alerts() async throws -> [SafetyAlert] { alertList }
    func create(level: SOSLevel, description: String, latitude: Double?, longitude: Double?, user: (id: String, name: String), notified: [String]) async throws {
        created.append((level, description, notified, latitude))
    }
    func resolve(alertID: String) async throws {}
}

// MARK: ViewModels

@MainActor
final class CommunityViewModelTests: XCTestCase {
    private func moderation(blocked: Set<String> = []) -> (CommunityModeration, MockModerationRepo) {
        let repo = MockModerationRepo()
        repo.blocked = blocked
        return (CommunityModeration(repository: repo), repo)
    }

    func testModerationBlocksAndReports() async {
        let (model, repo) = moderation()
        await model.block("OTHER", userID: "me")
        XCTAssertTrue(model.isBlocked("other"))
        XCTAssertTrue(repo.blocked.contains("other"))
        await model.block("ME", userID: "me")
        XCTAssertFalse(model.isBlocked("me"))
        await model.report(.listing(.product, id: "1", ownerID: "o"), reason: .spam, userID: "me")
        XCTAssertEqual(repo.reports.count, 1)
    }

    func testThreadReceiverAndSending() async {
        let threads = MockThreads()
        let (mod, _) = moderation()
        let route = ChatRoute(kind: .service, threadID: "t", ownerID: "OWNER", title: "T")
        let client = ThreadChatViewModel(route: route, userID: "Client", repository: threads, uploader: nil, moderation: mod)
        XCTAssertEqual(client.receiverID, "owner")
        client.draft = "  oi  "
        XCTAssertTrue(client.canSend)
        await client.send()
        XCTAssertEqual(threads.sent.first?.content, "oi")
        XCTAssertEqual(threads.sent.first?.receiver, "owner")
        XCTAssertEqual(client.draft, "")

        // O dono só responde a quem já escreveu.
        let owner = ThreadChatViewModel(route: route, userID: "owner", repository: threads, uploader: nil, moderation: mod)
        owner.draft = "oi"
        XCTAssertFalse(owner.canSend)
        threads.stored = [ThreadMessage(id: "1", senderID: "client", receiverID: "owner", content: "hi")]
        await owner.reload()
        XCTAssertEqual(owner.receiverID, "client")
        XCTAssertTrue(owner.canSend)
    }

    func testThreadHidesBlockedSenders() async {
        let threads = MockThreads()
        threads.stored = [ThreadMessage(id: "1", senderID: "bad", content: "x"), ThreadMessage(id: "2", senderID: "ok", content: "y")]
        let (mod, _) = moderation(blocked: ["bad"])
        let model = ThreadChatViewModel(route: ChatRoute(kind: .ride, threadID: "t", ownerID: "o", title: "T"), userID: "me",
                                        repository: threads, uploader: nil, moderation: mod)
        await model.load()
        XCTAssertEqual(model.messages.map(\.senderID), ["ok"])
        XCTAssertFalse(model.supportsImages)
    }

    func testServicesChatAndReviewRules() async {
        let repo = MockServices()
        let threads = MockThreads()
        let xp = RecordingXP()
        let (mod, _) = moderation()
        let model = ServicesViewModel(repository: repo, threads: threads, uploader: NoUpload(), xp: xp, moderation: mod)
        let provider = ServiceProvider(id: "p", userID: "owner", name: "Beto")

        let route = await model.startChat(with: provider, userID: "client")
        XCTAssertEqual(route?.threadID, "p")
        XCTAssertEqual(threads.sent.count, 1)
        XCTAssertEqual(xp.actions, ["REQUEST_SERVICE"])

        // O dono abre o chat sem mandar mensagem nem ganhar XP.
        let ownRoute = await model.startChat(with: provider, userID: "OWNER")
        XCTAssertNotNil(ownRoute)
        XCTAssertEqual(threads.sent.count, 1)

        let own = await model.review(provider, rating: 5, comment: "", userID: "owner", userName: "B")
        XCTAssertFalse(own)
        let invalid = await model.review(provider, rating: 6, comment: "", userID: "client", userName: "C")
        XCTAssertFalse(invalid)
        // Só avalia depois que os dois confirmam o serviço.
        let locked = await model.review(provider, rating: 4, comment: "", userID: "client", userName: "C")
        XCTAssertFalse(locked)
        XCTAssertEqual(model.notice, ServicesViewModel.reviewLockedText)
        repo.done = ["p"]
        await model.load(userID: "client")
        let ok = await model.review(provider, rating: 4, comment: " bom ", userID: "client", userName: "C")
        XCTAssertTrue(ok)
        XCTAssertEqual(repo.reviews, 1)
        // A segunda vez edita a mesma avaliação, sem novo XP.
        let edit = await model.review(provider, rating: 5, comment: "", userID: "client", userName: "C")
        XCTAssertTrue(edit)
        XCTAssertEqual(repo.edited, ["rv"])
        XCTAssertEqual(xp.actions.filter { $0 == "REVIEW_SERVICE" }.count, 1)
    }

    func testJobsFilterChatAndNoReview() async {
        let repo = MockServices(); repo.done = ["j"]
        repo.list = [ServiceProvider(id: "s", userID: "a", name: "Aulas"), ServiceProvider(id: "j", userID: "b", name: "Garçom", isJob: true)]
        let threads = MockThreads(); let xp = RecordingXP()
        let (mod, _) = moderation()
        let model = ServicesViewModel(repository: repo, threads: threads, uploader: NoUpload(), xp: xp, moderation: mod)
        await model.load(userID: "me")
        model.filter = .jobs
        XCTAssertEqual(model.providers.map(\.id), ["j"])
        model.filter = .services
        XCTAssertEqual(model.providers.map(\.id), ["s"])
        XCTAssertFalse(model.canReview(repo.list[1]))
        let route = await model.startChat(with: repo.list[1], userID: "me")
        XCTAssertEqual(route?.allowsCompletion, false)
        XCTAssertTrue(threads.sent.first?.content.contains("Garçom") == true)
        XCTAssertTrue(xp.actions.isEmpty)
        XCTAssertTrue(JobType.canPost(userType: "comerciante"))
        XCTAssertFalse(JobType.canPost(userType: "premium_user"))
    }

    func testServiceCompletionInChat() async {
        let threads = MockThreads()
        threads.stored = [ThreadMessage(id: "1", senderID: "client", receiverID: "owner", content: "oi")]
        let (mod, _) = moderation()
        let done = MockCompletion()
        let route = ChatRoute(kind: .service, threadID: "p", ownerID: "owner", title: "T", allowsCompletion: true)
        let client = ThreadChatViewModel(route: route, userID: "client", repository: threads, uploader: nil, moderation: mod, completion: done)
        XCTAssertEqual(client.completionState, .hidden)
        await client.reload()
        XCTAssertEqual(client.completionState, .canMark)
        await client.markDone()
        XCTAssertEqual(client.completionState, .waitingOther)
        let owner = ThreadChatViewModel(route: route, userID: "owner", repository: threads, uploader: nil, moderation: mod, completion: done)
        await owner.reload()
        XCTAssertEqual(owner.completionState, .needsMyConfirmation)
        await owner.markDone()
        XCTAssertEqual(owner.completionState, .done)
        // O prestador informa o cliente; o cliente não manda ninguém.
        XCTAssertEqual(done.marks, [nil, "client"])
    }

    func testServicesSaveUploadsNewPhotosAndKeepsOld() async {
        let repo = MockServices()
        let (mod, _) = moderation()
        let model = ServicesViewModel(repository: repo, threads: MockThreads(), uploader: NoUpload(), xp: StubXP(), moderation: mod)
        var draft = ServiceDraft()
        let rejected = await model.save(draft, newPhotos: [], keeping: [], editing: nil, userID: "u")
        XCTAssertFalse(rejected)
        draft.name = "Aulas"; draft.description = "Surf"
        let saved = await model.save(draft, newPhotos: [Data([1])], keeping: ["old"], editing: nil, userID: "u")
        XCTAssertTrue(saved)
        XCTAssertEqual(repo.saved.first?.1, ["old", "https://x/services.jpg"])
    }

    func testRidesHidePastAndBlocked() async {
        let repo = MockRides()
        repo.list = [
            Ride(id: "past", driverID: "a", origin: "A", destination: "B", date: "2020-01-01", time: "10:00"),
            Ride(id: "future", driverID: "b", origin: "A", destination: "B", date: "2099-01-01", time: "10:00"),
            Ride(id: "blocked", driverID: "bad", origin: "A", destination: "B", date: "2099-01-01", time: "10:00"),
        ]
        let (mod, _) = moderation(blocked: ["bad"])
        let model = RidesViewModel(repository: repo, threads: MockThreads(), xp: StubXP(), moderation: mod)
        await model.load(userID: "me")
        XCTAssertEqual(model.rides.map(\.id), ["future"])
    }

    func testRideRequestSendsIntroAndAwardsOncePerRequester() async {
        let threads = MockThreads()
        let xp = RecordingXP()
        let (mod, _) = moderation()
        let model = RidesViewModel(repository: MockRides(), threads: threads, xp: xp, moderation: mod)
        let ride = Ride(id: "r", driverID: "driver", driverName: "Ana", origin: "Itacaré", destination: "Ilhéus", date: "2099-01-01", time: "10:00")
        let route = await model.startChat(for: ride, userID: "me")
        XCTAssertEqual(route?.title, "Itacaré → Ilhéus")
        XCTAssertEqual(threads.sent.first?.content, "Olá Ana! Tenho interesse na carona de Itacaré para Ilhéus.")
        XCTAssertEqual(xp.actions, ["REQUEST_RIDE"])
        let ownRoute = await model.startChat(for: ride, userID: "DRIVER")
        XCTAssertNotNil(ownRoute)
        XCTAssertEqual(threads.sent.count, 1)
    }

    func testRideCreationAwardsXPAndFailureShowsNotice() async {
        let xp = RecordingXP()
        let (mod, _) = moderation()
        let model = RidesViewModel(repository: MockRides(), threads: MockThreads(), xp: xp, moderation: mod)
        var draft = RideDraft()
        let rejected = await model.create(draft, userID: "me", userName: "Eu")
        XCTAssertFalse(rejected)
        draft.origin = "A"; draft.destination = "B"
        let created = await model.create(draft, userID: "me", userName: "Eu")
        XCTAssertTrue(created)
        XCTAssertEqual(xp.actions, ["OFFER_RIDE"])
    }

    func testMarketSearchIgnoresAccentsAndFiltersCategory() async {
        let repo = MockMarket()
        repo.list = [
            MarketProduct(id: "1", sellerID: "a", title: "Violão Giannini", category: "outro"),
            MarketProduct(id: "2", sellerID: "b", title: "Prancha", description: "ótima", category: "esporte"),
            MarketProduct(id: "3", sellerID: "bad", title: "Violão bloqueado", category: "outro"),
        ]
        let (mod, _) = moderation(blocked: ["bad"])
        let model = MarketViewModel(repository: repo, uploader: NoUpload(), moderation: mod)
        await model.load(userID: "me")
        XCTAssertEqual(model.products.map(\.id), ["1", "2"])
        model.query = "violao"
        XCTAssertEqual(model.products.map(\.id), ["1"])
        model.query = "OTIMA"
        XCTAssertEqual(model.products.map(\.id), ["2"])
        model.query = ""
        model.category = "esporte"
        XCTAssertEqual(model.products.map(\.id), ["2"])
    }

    func testSalveToggleTransitions() async {
        let repo = MockSalve()
        let xp = RecordingXP()
        let (mod, _) = moderation()
        let model = SalveViewModel(repository: repo, xp: xp, moderation: mod)
        let none = SOSContact(relationID: "1", contactID: "x", name: "X", status: .none, senderID: nil)
        await model.toggle(none, userID: "ME")
        XCTAssertEqual(repo.statuses.last?.0, .pending)
        XCTAssertEqual(repo.statuses.last?.1, "me")
        let incoming = SOSContact(relationID: "2", contactID: "y", name: "Y", status: .pending, senderID: "y")
        await model.toggle(incoming, userID: "me")
        XCTAssertEqual(repo.statuses.last?.0, .accepted)
        XCTAssertNil(repo.statuses.last?.1 ?? nil)
        let accepted = SOSContact(relationID: "3", contactID: "z", name: "Z", status: .accepted, senderID: nil)
        await model.toggle(accepted, userID: "me")
        XCTAssertEqual(repo.statuses.last?.0, SOSContact.Status.none)
        XCTAssertEqual(xp.actions, ["SEND_SOS_INVITE", "ACCEPT_SOS"])
    }

    func testAlertsAreVisibleOnlyToTheNotifiedRecentAndNotBlocked() async {
        let repo = MockSalve()
        let now = Date()
        repo.alertList = [
            SafetyAlert(id: "mine", userID: "me", title: "A", createdAt: now),
            SafetyAlert(id: "forMe", userID: "other", title: "B", createdAt: now, notifiedUserIDs: ["me"]),
            SafetyAlert(id: "notForMe", userID: "other", title: "C", createdAt: now, notifiedUserIDs: ["x"]),
            SafetyAlert(id: "old", userID: "me", title: "D", createdAt: now.addingTimeInterval(-72 * 3600)),
            SafetyAlert(id: "blocked", userID: "bad", title: "E", createdAt: now, notifiedUserIDs: ["me"]),
        ]
        let (mod, _) = moderation(blocked: ["bad"])
        let model = SalveViewModel(repository: repo, xp: StubXP(), moderation: mod, now: { now })
        await model.load(userID: "ME")
        XCTAssertEqual(Set(model.alerts(for: "me").map(\.id)), ["mine", "forMe"])
    }

    func testCriticalAlertNotifiesWholeNetworkAndOthersNeedTextAndContacts() async {
        let repo = MockSalve()
        repo.people = [
            SOSContact(relationID: "1", contactID: "a", name: "A", status: .accepted, senderID: nil),
            SOSContact(relationID: "2", contactID: "b", name: "B", status: .pending, senderID: "b"),
            SOSContact(relationID: "3", contactID: "c", name: "C", status: .accepted, senderID: nil),
        ]
        let (mod, _) = moderation()
        let model = SalveViewModel(repository: repo, xp: StubXP(), moderation: mod)
        await model.load(userID: "me")
        let critical = await model.send(level: .critical, description: "", notify: [], latitude: nil, longitude: nil, userID: "me", userName: "Eu")
        XCTAssertTrue(critical)
        XCTAssertEqual(repo.created.last?.2, ["a", "c"])
        XCTAssertNil(repo.created.last?.3)

        let noText = await model.send(level: .help, description: "  ", notify: ["a"], latitude: nil, longitude: nil, userID: "me", userName: "Eu")
        XCTAssertFalse(noText)
        let noContact = await model.send(level: .help, description: "atolado", notify: [], latitude: nil, longitude: nil, userID: "me", userName: "Eu")
        XCTAssertFalse(noContact)
        let ok = await model.send(level: .danger, description: "suspeito", notify: ["a"], latitude: -14.2, longitude: -38.9, userID: "me", userName: "Eu")
        XCTAssertTrue(ok)
        XCTAssertEqual(repo.created.count, 2)
        XCTAssertEqual(repo.created.last?.0, .danger)
    }
}
