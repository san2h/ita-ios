import SwiftUI

/// Atalho da Home. Os ids e nomes seguem o catálogo do Android (`atalhosCatalogo.jsx`) onde a tela já existe no iPhone;
/// "Quiz" entra no lugar de Turismo e "Delivery" no de Mob até essas telas serem portadas.
struct QuickAction: Identifiable, Equatable {
    let id: String
    let title: String
    /// Nome em `AppIcon`.
    let icon: String
    var iconSize: CGFloat = 36
    /// Sub-aba do +iTA que o atalho abre. `nil` = tela própria, fora do +iTA.
    let premiumTab: String?
    /// Exige plano Premium (mostra o cadeado).
    let isRestricted: Bool
    /// `false` enquanto a tela nativa não existe: o atalho fica escondido.
    let isAvailable: Bool

    private init(_ id: String, _ title: String, _ icon: String, size: CGFloat = 36, premiumTab: String? = nil,
                 restricted: Bool = true, available: Bool? = nil) {
        self.id = id; self.title = title; self.icon = icon; iconSize = size
        self.premiumTab = premiumTab; isRestricted = restricted
        isAvailable = available ?? (premiumTab != nil)
    }

    static let all: [QuickAction] = [
        QuickAction("atitude", "Atitude Positiva", "peace", restricted: false, available: true),
        QuickAction("events", "Eventos", "calendar-days", restricted: false, available: true),
        QuickAction("games", "Quiz", "circle-help", restricted: false, available: true),
        QuickAction("surf", "Surf", "surf", size: 46, premiumTab: "surf"),
        QuickAction("delivery", "Delivery", "truck", premiumTab: "delivery"),
        QuickAction("marketplace", "Mercado", "shopping-bag", premiumTab: "marketplace"),
        QuickAction("rides", "Caronas", "van", size: 50, premiumTab: "rides"),
        QuickAction("community", "@+iTAgram", "newspaper"),
        QuickAction("loyalty", "Fidelidade", "gift", restricted: false, available: true),
        QuickAction("services", "Serviços", "wrench", premiumTab: "services"),
        QuickAction("clubs", "Clubes", "crown", premiumTab: "clubs"),
        QuickAction("salve", "Salve!", "siren", premiumTab: "salve"),
        QuickAction("rentals", "BnB", "house", premiumTab: "rentals"),
    ]

    static var available: [QuickAction] { all.filter(\.isAvailable) }
}

/// Quais atalhos aparecem na Home (guardado no aparelho): de 2 a 8, na ordem do catálogo, como no Android.
@MainActor
@Observable
final class HomeShortcutsStore {
    nonisolated static let minimum = 2
    nonisolated static let maximum = 8
    nonisolated static let standard = ["atitude", "events", "games", "delivery", "marketplace", "rides"]
    nonisolated private static let key = "home.shortcuts.v1"

    private(set) var ids: [String]
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        ids = Self.sanitized(defaults.stringArray(forKey: Self.key))
    }

    var actions: [QuickAction] { QuickAction.available.filter { ids.contains($0.id) } }

    /// Só ids com tela, sem repetir; fora do limite volta ao padrão.
    nonisolated static func sanitized(_ raw: [String]?) -> [String] {
        guard let raw else { return standard }
        let valid = QuickAction.available.map(\.id).filter(raw.contains)
        return (minimum...maximum).contains(valid.count) ? valid : standard
    }

    /// Liga ou desliga um atalho. Devolve o motivo quando o limite não deixa.
    func toggle(_ id: String) -> String? {
        if ids.contains(id) {
            guard ids.count > Self.minimum else { return "Mantenha pelo menos \(Self.minimum) atalhos na Home." }
            save(ids.filter { $0 != id })
        } else {
            guard ids.count < Self.maximum else { return "No máximo \(Self.maximum) atalhos na Home." }
            save(ids + [id])
        }
        return nil
    }

    func restore() { save(Self.standard) }

    private func save(_ new: [String]) {
        ids = Self.sanitized(new)
        defaults.set(ids, forKey: Self.key)
    }
}

/// Grade de atalhos: 2→2, 3→3, 4→4, 5–6→3 e 7–8→4 colunas (sem linha final desalinhada).
struct QuickActionsGrid: View {
    let actions: [QuickAction]
    let isPremium: Bool
    let onTap: (QuickAction) -> Void

    nonisolated static func columns(for count: Int) -> Int {
        switch count {
        case ...2: 2
        case 4, 7...: 4
        default: 3
        }
    }

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: Self.columns(for: actions.count))
        LazyVGrid(columns: columns, spacing: 16) {
            ForEach(actions) { action in
                Button { onTap(action) } label: { tile(action) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(action.isRestricted && !isPremium ? "\(action.title), exclusivo Premium" : action.title)
            }
        }
    }

    private func tile(_ action: QuickAction) -> some View {
        VStack(spacing: 6) {
            ShortcutIcon(action: action, side: 72)
                .overlay(alignment: .topTrailing) {
                    if action.isRestricted && !isPremium {
                        AppIcon("lock", size: 12)
                            .foregroundStyle(Color(hex: 0xF59E0B))
                            .padding(3)
                            .background(Color.night, in: Circle())
                            .overlay(Circle().strokeBorder(.white.opacity(0.1)))
                            .padding(4)
                    }
                }
            Text(action.title)
                .font(.play(.footnote))
                .foregroundStyle(Color(hex: 0xE5E7EB))
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}

private struct ShortcutIcon: View {
    let action: QuickAction
    let side: CGFloat

    var body: some View {
        AppIcon(action.icon, size: action.iconSize * side / 72)
            .foregroundStyle(Color(hex: 0xE2E8F0))
            .frame(width: side, height: side)
            .background(LinearGradient(colors: [Color(hex: 0x1E293B), Color(hex: 0x334155)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .clipShape(RoundedRectangle(cornerRadius: side * 0.25, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: side * 0.25, style: .continuous).strokeBorder(Color(hex: 0x94A3B8, opacity: 0.3)))
    }
}

/// Painel → Configurações: escolher os atalhos da Home (igual a `Configuracoes.jsx`).
struct HomeShortcutsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: HomeShortcutsStore
    @State private var notice: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text("ATALHOS DA HOME").font(.play(.subheadline, bold: true)).foregroundStyle(Color(hex: 0xCBD5E1))
                    Text("Escolha de \(HomeShortcutsStore.minimum) a \(HomeShortcutsStore.maximum) atalhos para aparecer na tela inicial. Selecionados: \(store.ids.count) de \(HomeShortcutsStore.maximum).")
                        .font(.play(.footnote)).foregroundStyle(.secondary).padding(.bottom, 6)
                    ForEach(QuickAction.available) { row($0) }
                    Button { store.restore(); notice = "Atalhos restaurados." } label: {
                        Label("Restaurar padrão", systemImage: "arrow.counterclockwise")
                            .font(.play(.subheadline, bold: true)).frame(maxWidth: .infinity, minHeight: 48)
                            .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 6)
                }
                .padding(16)
            }
            .nightBackground()
            .navigationTitle("Configurações")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Pronto") { dismiss() } } }
            .alert("Atalhos da Home", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(notice ?? "") }
        }
    }

    private func row(_ action: QuickAction) -> some View {
        let isOn = store.ids.contains(action.id)
        return Button { notice = store.toggle(action.id) } label: {
            HStack(spacing: 12) {
                ShortcutIcon(action: action, side: 40)
                Text(action.title).font(.play(.subheadline, bold: true)).frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: isOn ? "checkmark.square.fill" : "square")
                    .font(.title3).foregroundStyle(isOn ? Color.publicCyan : Color.secondary)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 56)
            .background(isOn ? Color.surface : Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(isOn ? Color.publicCyan.opacity(0.5) : .white.opacity(0.1)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
