import CoreGraphics
import XCTest
@testable import Itacare

final class FriendWebModelTests: XCTestCase {
    private func nodes(_ n: Int) -> [FriendWebNode] {
        (0..<n).map { FriendWebNode(id: "u\($0)", name: "Pessoa \($0) Silva", avatarURL: nil, xp: $0 * 100, isMe: $0 == 0) }
    }

    func testEdgeIsCanonical() {
        XCTAssertEqual(FriendWebEdge("b", "a"), FriendWebEdge("a", "b"))
        XCTAssertTrue(FriendWebEdge("a", "b").touches("b"))
    }

    func testMakeDropsUnknownSelfAndDuplicateEdges() {
        let web = FriendWeb.make(nodes: nodes(3), rawEdges: [("u0", "u1"), ("U1", "u0"), ("u1", "u1"), ("u2", "ghost"), ("u1", "u2")])
        XCTAssertEqual(web.edges.count, 2)
        XCTAssertTrue(web.hasEdge("u0", "u1"))
        XCTAssertFalse(web.hasEdge("u0", "u2"))
        XCTAssertEqual(web.degree(of: "u1"), 2)
    }

    func testNodeCapAndFirstName() {
        XCTAssertEqual(FriendWeb.make(nodes: nodes(60), rawEdges: []).nodes.count, FriendWeb.maxNodes)
        XCTAssertEqual(nodes(2)[1].firstName, "Pessoa")
    }

    func testLayoutStartsAtTopAndGoesClockwise() {
        let center = CGPoint(x: 100, y: 100)
        let top = FriendWebLayout.position(index: 0, count: 4, center: center, radius: 50)
        XCTAssertEqual(top.x, 100, accuracy: 0.001)
        XCTAssertEqual(top.y, 50, accuracy: 0.001)
        let right = FriendWebLayout.position(index: 1, count: 4, center: center, radius: 50)
        XCTAssertEqual(right.x, 150, accuracy: 0.001)
        XCTAssertEqual(right.y, 100, accuracy: 0.001)
    }

    func testControlPointPullsTowardCenter() {
        let center = CGPoint(x: 0, y: 0)
        let c = FriendWebLayout.control(from: CGPoint(x: -50, y: -50), to: CGPoint(x: 50, y: -50), center: center, pull: 1)
        XCTAssertEqual(c.x, 0, accuracy: 0.001)
        XCTAssertEqual(c.y, 0, accuracy: 0.001)
        let straight = FriendWebLayout.control(from: CGPoint(x: -50, y: -50), to: CGPoint(x: 50, y: -50), center: center, pull: 0)
        XCTAssertEqual(straight.y, -50, accuracy: 0.001)
    }

    func testLabelSides() {
        XCTAssertEqual(FriendWebLayout.labelSide(index: 0, count: 8), .top)
        XCTAssertEqual(FriendWebLayout.labelSide(index: 4, count: 8), .bottom)
        XCTAssertEqual(FriendWebLayout.labelSide(index: 2, count: 8), .trailing)
        XCTAssertEqual(FriendWebLayout.labelSide(index: 6, count: 8), .leading)
    }
}

@MainActor
final class FriendWebViewModelTests: XCTestCase {
    private struct Loader: FriendWebLoading {
        let web: FriendWeb
        func web(for userID: String, me: FriendWebNode, blocked: Set<String>) async throws -> FriendWeb { web }
    }

    private func model() -> FriendWebViewModel {
        let nodes = (0..<4).map { FriendWebNode(id: "u\($0)", name: "P\($0)", avatarURL: nil, xp: 0) }
        let web = FriendWeb.make(nodes: nodes, rawEdges: [("u0", "u1"), ("u1", "u2")])
        return FriendWebViewModel(loader: Loader(web: web), preloaded: web)
    }

    func testSingleSelectionHighlightsItsEdges() {
        let m = model()
        m.tap("u1")
        XCTAssertTrue(m.isHighlighted(FriendWebEdge("u0", "u1")))
        XCTAssertTrue(m.isHighlighted(FriendWebEdge("u1", "u2")))
        XCTAssertEqual(m.badge(for: "u1"), "ESCOLHIDO")
        m.tap("u1")
        XCTAssertTrue(m.selection.isEmpty)
    }

    func testPairSelectionShowsOnlyThatEdge() {
        let m = model()
        m.tap("u0"); m.tap("u1")
        XCTAssertTrue(m.isHighlighted(FriendWebEdge("u0", "u1")))
        XCTAssertFalse(m.isHighlighted(FriendWebEdge("u1", "u2")))
        XCTAssertEqual(m.badge(for: "u1"), "CONECTADO")
        m.tap("u3")
        XCTAssertEqual(m.selection, ["u3"])
        m.tap("u0")
        XCTAssertEqual(m.badge(for: "u0"), "SEM LIGAÇÃO")
        XCTAssertEqual(m.selectionText, "P3 e P0 ainda não são amigos.")
    }

    func testSummary() {
        XCTAssertEqual(model().summary, "3 conexões · 2 ligações na teia")
        let empty = FriendWebViewModel(loader: Loader(web: .empty))
        XCTAssertTrue(empty.summary.contains("QR"))
    }
}
