import XCTest
@testable import Itacare

@MainActor
final class NotificationTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_785_000_000)
    private let me = "aaaaaaaa-0000-0000-0000-000000000001"

    private struct StubRepo: NotificationRepository {
        let items: [AppNotification]
        func fetch(userID: String, isAdmin: Bool, now: Date) async -> NotificationFetch { NotificationFetch(items: items) }
    }

    private func item(_ id: String, ageSeconds: Double?) -> AppNotification {
        AppNotification(id: id, kind: .friendRequest, date: ageSeconds.map { now.addingTimeInterval(-$0) }, title: id, message: "m")
    }

    func testBadgeText() {
        XCTAssertNil(NotificationRules.badgeText(0))
        XCTAssertEqual(NotificationRules.badgeText(3), "3")
        XCTAssertEqual(NotificationRules.badgeText(10), "9+")
    }

    func testPreviewFlattensAndTruncates() {
        XCTAssertEqual(NotificationRules.preview("a\n\n b"), "a b")
        let long = String(repeating: "x", count: 200)
        XCTAssertEqual(NotificationRules.preview(long, limit: 10).count, 10)
    }

    func testUnreadUsesLastSeen() {
        let items = [item("a", ageSeconds: 10), item("b", ageSeconds: 1000)]
        XCTAssertEqual(NotificationRules.unreadCount(items, lastSeen: nil), 2)
        XCTAssertEqual(NotificationRules.unreadCount(items, lastSeen: now.addingTimeInterval(-100)), 1)
    }

    func testBuilderSkipsBlockedAndOldAlerts() {
        var raw = RawNotificationSources()
        raw.messages = [
            .init(kind: .serviceChat, id: "1", senderID: "BAD", date: now, content: "oi"),
            .init(kind: .rideChat, id: "2", senderID: "ok", date: now, content: "carona")
        ]
        raw.alerts = [
            SafetyAlert(id: "old", userID: "x", title: "t", createdAt: now.addingTimeInterval(-49 * 3600), notifiedUserIDs: [me]),
            SafetyAlert(id: "mine", userID: me, title: "t", createdAt: now, notifiedUserIDs: [me]),
            SafetyAlert(id: "sos", userID: "x", userName: "Ana", title: "t", isSOS: true, createdAt: now, notifiedUserIDs: [me])
        ]
        let items = NotificationBuilder.make(raw, names: ["ok": "Bia"], blocked: ["bad"], me: me, now: now)
        XCTAssertEqual(Set(items.map(\.id)), ["chat-rideChat-2", "alert-sos"])
        XCTAssertEqual(items.first { $0.id == "chat-rideChat-2" }?.title, "Carona: Bia")
        XCTAssertEqual(items.first { $0.id == "alert-sos" }?.kind, .sosAlert)
    }

    func testClaimsForAdminAndOwner() {
        var raw = RawNotificationSources()
        raw.pendingClaims = [.init(id: "1", status: "pending", merchantName: "Bar", date: now)]
        raw.myClaims = [.init(id: "2", status: "approved", merchantName: "Loja", date: now), .init(id: "3", status: "rejected", merchantName: "Café", date: now)]
        let kinds = Set(NotificationBuilder.make(raw, names: [:], blocked: [], me: me, now: now).map(\.kind))
        XCTAssertEqual(kinds, [.adminClaim, .claimApproved, .claimRejected])
    }

    func testDestinations() {
        XCTAssertEqual(NotificationKind.serviceChat.destination, NotificationDestination(tab: .premium, premiumSection: "services"))
        XCTAssertEqual(NotificationKind.friendRequest.destination.tab, .profile)
        for kind in NotificationKind.allCases where kind.destination.tab == .premium {
            XCTAssertTrue(PremiumSection(rawValue: kind.destination.premiumSection ?? "") != nil, "\(kind)")
        }
    }

    func testViewModelDismissAndOpenPanel() async {
        let state = InMemoryNotificationState()
        let model = NotificationsViewModel(repository: StubRepo(items: [item("a", ageSeconds: 10), item("b", ageSeconds: 20)]), state: state, now: { self.now })
        await model.refresh(userID: me, isAdmin: false)
        XCTAssertEqual(model.items.map(\.id), ["a", "b"])
        XCTAssertEqual(model.unreadCount, 2)
        model.openPanel()
        XCTAssertEqual(model.unreadCount, 0)
        XCTAssertEqual(model.highlightedIDs, ["a", "b"])
        model.dismiss("a")
        XCTAssertEqual(model.items.map(\.id), ["b"])
        model.dismissAll()
        XCTAssertTrue(model.items.isEmpty)
        await model.refresh(userID: me, isAdmin: false)
        XCTAssertTrue(model.items.isEmpty, "dispensados não voltam")
    }

    func testUndatedItemGetsFirstSeenDate() async {
        let model = NotificationsViewModel(repository: StubRepo(items: [item("n", ageSeconds: nil)]), state: InMemoryNotificationState(), now: { self.now })
        await model.refresh(userID: me, isAdmin: false)
        XCTAssertEqual(model.items.first?.date, now)
    }

    func testResetClears() async {
        let model = NotificationsViewModel(repository: StubRepo(items: [item("a", ageSeconds: 1)]), state: InMemoryNotificationState(), now: { self.now })
        await model.refresh(userID: me, isAdmin: false)
        model.reset()
        XCTAssertTrue(model.items.isEmpty)
        XCTAssertEqual(model.unreadCount, 0)
    }
}
