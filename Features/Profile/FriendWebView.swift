import SwiftUI

@MainActor
@Observable
final class FriendWebViewModel {
    enum State: Equatable { case loading, loaded, failed }

    private(set) var web: FriendWeb = .empty
    private(set) var state: State = .loading
    /// Até dois nós escolhidos: o primeiro destaca suas conexões; o segundo mostra a ligação entre os dois.
    private(set) var selection: [String] = []

    private let loader: FriendWebLoading
    /// Dados fictícios dos prints: nunca recarrega do servidor.
    private let isFixed: Bool

    init(loader: FriendWebLoading, preloaded: FriendWeb? = nil, selection: [String] = []) {
        self.loader = loader
        self.isFixed = preloaded != nil
        if let preloaded { web = preloaded; state = .loaded; self.selection = selection }
    }

    func load(userID: String, me: FriendWebNode, blocked: Set<String>) async {
        guard !isFixed else { return }
        if web.nodes.isEmpty { state = .loading }
        do {
            web = try await loader.web(for: userID, me: me, blocked: blocked)
            state = .loaded
        } catch {
            state = web.nodes.isEmpty ? .failed : .loaded
        }
    }

    func tap(_ id: String) {
        if selection == [id] { selection = []; return }
        if selection.count == 1 { selection = [selection[0], id]; return }
        selection = [id]
    }

    func clearSelection() { selection = [] }

    func isHighlighted(_ edge: FriendWebEdge) -> Bool {
        switch selection.count {
        case 1: return edge.touches(selection[0])
        case 2: return edge == FriendWebEdge(selection[0], selection[1])
        default: return false
        }
    }

    /// Texto do selo sob cada nó escolhido (equivale aos selos "WROTE"/"ABOUT" do desenho de referência).
    func badge(for id: String) -> String? {
        guard let index = selection.firstIndex(of: id) else { return nil }
        if index == 0 { return "ESCOLHIDO" }
        return web.hasEdge(selection[0], id) ? "CONECTADO" : "SEM LIGAÇÃO"
    }

    var summary: String {
        let people = web.nodes.count
        let links = web.edges.count
        if people <= 1 { return "Conecte-se com amigos pelo QR Code para ver sua teia." }
        return "\(people - 1) conex\(people - 1 == 1 ? "ão" : "ões") · \(links) ligaç\(links == 1 ? "ão" : "ões") na teia"
    }

    var selectionText: String? {
        guard let first = selection.first, let a = web.nodes.first(where: { $0.id == first }) else { return nil }
        if selection.count == 2, let b = web.nodes.first(where: { $0.id == selection[1] }) {
            return web.hasEdge(a.id, b.id) ? "\(a.firstName) e \(b.firstName) são amigos." : "\(a.firstName) e \(b.firstName) ainda não são amigos."
        }
        let n = web.degree(of: a.id)
        return "\(a.name): \(n) conex\(n == 1 ? "ão" : "ões") na sua teia"
    }
}

/// Teia de amigos: todos em círculo, com curvas ligando quem é amigo de quem.
struct FriendWebView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss
    let model: FriendWebViewModel
    var meName: String
    var meAvatar: URL?
    var meXP: Int

    @State private var showList = false
    private let paper = Color(red: 0.96, green: 0.94, blue: 0.90)

    private var userID: String? { environment.session.userID?.uuidString.lowercased() }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Text(model.summary).font(.play(.footnote)).foregroundStyle(.secondary).padding(.top, 8)
                Picker("Modo", selection: $showList) {
                    Text("Teia").tag(false)
                    Text("Lista").tag(true)
                }
                .pickerStyle(.segmented).padding(16)
                content
                if let text = model.selectionText {
                    Text(text).font(.play(.footnote, bold: true)).padding(12).frame(maxWidth: .infinity).background(.bar)
                }
            }
            .background(paper.ignoresSafeArea())
            .navigationTitle("Teia de amigos")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fechar") { dismiss() } } }
        }
        .task {
            guard let userID else { return }
            let me = FriendWebNode(id: userID, name: meName, avatarURL: meAvatar, xp: meXP, isMe: true)
            await model.load(userID: userID, me: me, blocked: environment.community.moderation.blocked)
        }
    }

    @ViewBuilder private var content: some View {
        switch model.state {
        case .loading: ProgressView().frame(maxHeight: .infinity)
        case .failed:
            ContentUnavailableView("Sem conexão", systemImage: "wifi.exclamationmark", description: Text("Não foi possível carregar sua teia."))
        case .loaded:
            if showList { list } else { WebCanvas(model: model) }
        }
    }

    private var list: some View {
        List(model.web.nodes.filter { !$0.isMe }) { node in
            HStack(spacing: 12) {
                WebAvatar(node: node, size: 40)
                VStack(alignment: .leading) {
                    Text(node.name).font(.play(.body, bold: true))
                    Text("\(node.level.emoji) \(node.level.name) · \(model.web.degree(of: node.id)) conexões").font(.play(.caption)).foregroundStyle(.secondary)
                }
            }
        }
        .scrollContentBackground(.hidden)
    }
}

private struct WebCanvas: View {
    let model: FriendWebViewModel

    var body: some View {
        GeometryReader { proxy in
            let nodes = model.web.nodes
            let count = nodes.count
            let avatar: CGFloat = count > 24 ? 34 : (count > 14 ? 42 : 50)
            let margin = avatar / 2 + 56
            let radius = max(40, min(proxy.size.width, proxy.size.height) / 2 - margin)
            let center = CGPoint(x: proxy.size.width / 2, y: proxy.size.height / 2)
            let index = Dictionary(nodes.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
            let anySelected = !model.selection.isEmpty

            ZStack {
                Canvas { context, _ in
                    func point(_ id: String) -> CGPoint? {
                        index[id].map { FriendWebLayout.position(index: $0, count: count, center: center, radius: radius) }
                    }
                    // Arestas apagadas primeiro, destacadas por cima.
                    for highlighted in [false, true] {
                        for edge in model.web.edges where model.isHighlighted(edge) == highlighted {
                            guard let p = point(edge.a), let q = point(edge.b), let ia = index[edge.a] else { continue }
                            var path = Path()
                            path.move(to: p)
                            path.addQuadCurve(to: q, control: FriendWebLayout.control(from: p, to: q, center: center))
                            if highlighted {
                                context.stroke(path, with: .color(Color(red: 0.89, green: 0.33, blue: 0.18)),
                                               style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                            } else {
                                let tint = Color(hex: nodes[ia].level.colorHex)
                                context.stroke(path, with: .color(tint.opacity(anySelected ? 0.10 : 0.45)),
                                               style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
                            }
                        }
                    }
                }
                .accessibilityHidden(true)

                ForEach(Array(nodes.enumerated()), id: \.element.id) { i, node in
                    let pos = FriendWebLayout.position(index: i, count: count, center: center, radius: radius)
                    let side = FriendWebLayout.labelSide(index: i, count: count)
                    nodeView(node, avatar: avatar, side: side)
                        .position(pos)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { model.clearSelection() }
        }
    }

    private func nodeView(_ node: FriendWebNode, avatar: CGFloat, side: FriendWebLayout.LabelSide) -> some View {
        let dimmed = !model.selection.isEmpty && !model.selection.contains(node.id)
        let label = Text(node.isMe ? "Você" : node.firstName)
            .font(.play(.caption, bold: true)).lineLimit(1).fixedSize()
        let badge = model.badge(for: node.id).map { text in
            Text(text).font(.system(size: 9, weight: .heavy)).foregroundStyle(.white)
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(Color(red: 0.89, green: 0.33, blue: 0.18), in: Capsule())
        }
        return Button { model.tap(node.id) } label: {
            Group {
                switch side {
                case .top: VStack(spacing: 2) { label; WebAvatar(node: node, size: avatar); badge }
                case .bottom: VStack(spacing: 2) { WebAvatar(node: node, size: avatar); label; badge }
                case .leading: HStack(spacing: 6) { label; WebAvatar(node: node, size: avatar) }
                case .trailing: HStack(spacing: 6) { WebAvatar(node: node, size: avatar); label }
                }
            }
            .opacity(dimmed ? 0.45 : 1)
            .frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(node.isMe ? "Você" : node.name), \(model.web.degree(of: node.id)) conexões")
        .accessibilityAddTraits(model.selection.contains(node.id) ? .isSelected : [])
    }
}

private struct WebAvatar: View {
    let node: FriendWebNode
    let size: CGFloat

    var body: some View {
        Group {
            if let url = node.avatarURL {
                AsyncImage(url: url) { image in image.resizable().scaledToFill() } placeholder: { fallback }
            } else {
                fallback
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous).stroke(Color(hex: node.level.colorHex), lineWidth: node.isMe ? 3 : 2))
    }

    private var fallback: some View {
        ZStack {
            Color(hex: node.level.colorHex).opacity(0.25)
            Text(node.level.emoji).font(.system(size: size * 0.5))
        }
    }
}
