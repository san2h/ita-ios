import CoreGraphics
import Foundation

/// Uma pessoa na Teia de amigos.
struct FriendWebNode: Identifiable, Equatable, Sendable {
    let id: String
    var name: String
    var avatarURL: URL?
    var xp: Int
    var isMe: Bool = false

    var level: XPLevel { XPLevel.level(for: xp) }
    var firstName: String { String(name.split(separator: " ").first ?? "Morador") }
}

struct FriendWebEdge: Hashable, Sendable {
    let a: String
    let b: String

    init(_ a: String, _ b: String) {
        // Ordem canônica: A–B e B–A são a mesma conexão.
        if a <= b { self.a = a; self.b = b } else { self.a = b; self.b = a }
    }

    func touches(_ id: String) -> Bool { a == id || b == id }
}

/// A rede do usuário: ele, seus amigos aceitos e as conexões que existem entre eles.
struct FriendWeb: Equatable, Sendable {
    static let maxNodes = 40

    var nodes: [FriendWebNode]
    var edges: Set<FriendWebEdge>

    static let empty = FriendWeb(nodes: [], edges: [])

    func degree(of id: String) -> Int { edges.filter { $0.touches(id) }.count }
    func hasEdge(_ x: String, _ y: String) -> Bool { edges.contains(FriendWebEdge(x, y)) }

    /// Só mantém arestas cujos dois lados são nós conhecidos e diferentes entre si.
    static func make(nodes: [FriendWebNode], rawEdges: [(String, String)]) -> FriendWeb {
        let capped = Array(nodes.prefix(maxNodes))
        let ids = Set(capped.map(\.id))
        let edges = rawEdges.compactMap { pair -> FriendWebEdge? in
            let a = pair.0.lowercased(), b = pair.1.lowercased()
            return a != b && ids.contains(a) && ids.contains(b) ? FriendWebEdge(a, b) : nil
        }
        return FriendWeb(nodes: capped, edges: Set(edges))
    }
}

/// Geometria do círculo (pura, para testar): nós a partir do topo, em sentido horário.
enum FriendWebLayout {
    static func angle(index: Int, count: Int) -> Double {
        guard count > 0 else { return -.pi / 2 }
        return Double(index) / Double(count) * 2 * .pi - .pi / 2
    }

    static func position(index: Int, count: Int, center: CGPoint, radius: CGFloat) -> CGPoint {
        let theta = angle(index: index, count: count)
        return CGPoint(x: center.x + radius * CGFloat(cos(theta)), y: center.y + radius * CGFloat(sin(theta)))
    }

    /// Ponto de controle da curva: puxa a aresta para o centro (quanto mais longe os nós, mais fundo a curva),
    /// como no desenho de referência. `pull` 0 = reta, 1 = passa pelo centro.
    static func control(from p: CGPoint, to q: CGPoint, center: CGPoint, pull: CGFloat = 0.85) -> CGPoint {
        let mid = CGPoint(x: (p.x + q.x) / 2, y: (p.y + q.y) / 2)
        return CGPoint(x: mid.x + (center.x - mid.x) * pull, y: mid.y + (center.y - mid.y) * pull)
    }

    /// Lado do rótulo (nome) em relação ao avatar, para não cobrir as curvas.
    enum LabelSide { case top, bottom, leading, trailing }

    static func labelSide(index: Int, count: Int) -> LabelSide {
        let theta = angle(index: index, count: count)
        let dx = cos(theta), dy = sin(theta)
        if abs(dy) > 0.85 { return dy < 0 ? .top : .bottom }
        return dx < 0 ? .leading : .trailing
    }
}
