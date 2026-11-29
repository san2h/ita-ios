import Foundation
import Observation

@MainActor
@Observable
final class NotificationsViewModel {
    /// Avisos visíveis (sem os dispensados), do mais novo para o mais antigo.
    private(set) var items: [AppNotification] = []
    private(set) var unreadCount = 0
    /// Avisos que eram novos quando o painel foi aberto (ganham o ponto azul enquanto o painel está aberto).
    private(set) var highlightedIDs: Set<String> = []
    private(set) var failedSources: [String] = []
    private(set) var isLoading = false
    private(set) var hasLoaded = false

    private let repository: NotificationRepository
    private let state: NotificationStateStoring
    private let now: () -> Date
    private var userID: String?
    private var all: [AppNotification] = []

    init(repository: NotificationRepository, state: NotificationStateStoring = UserDefaultsNotificationState(), now: @escaping () -> Date = Date.init) {
        self.repository = repository; self.state = state; self.now = now
    }

    func refresh(userID: String, isAdmin: Bool) async {
        guard !isLoading else { return }
        isLoading = true; defer { isLoading = false }
        let id = userID.lowercased()
        if self.userID != id { reset(); self.userID = id }
        let current = now()
        let result = await repository.fetch(userID: id, isAdmin: isAdmin, now: current)
        let stamped = result.items.map { item -> AppNotification in
            guard item.date == nil else { return item }
            var copy = item
            copy.date = state.firstSeen(id: item.id, userID: id, now: current)
            return copy
        }
        all = stamped.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
        failedSources = result.failedSources
        hasLoaded = true
        applyVisibility()
    }

    /// Ao abrir o painel: guarda o que era novo e zera o contador.
    func openPanel() {
        guard let userID else { return }
        let last = state.lastSeen(userID: userID)
        highlightedIDs = Set(items.filter { NotificationRules.isNew($0, lastSeen: last) }.map(\.id))
        state.saveLastSeen(now(), userID: userID)
        unreadCount = 0
    }

    func closePanel() { highlightedIDs = [] }

    func dismiss(_ id: String) {
        guard let userID else { return }
        state.saveDismissedIDs(state.dismissedIDs(userID: userID) + [id], userID: userID)
        applyVisibility()
    }

    func dismissAll() {
        guard let userID else { return }
        state.saveDismissedIDs(state.dismissedIDs(userID: userID) + items.map(\.id), userID: userID)
        applyVisibility()
    }

    /// Saiu da conta: some tudo.
    func reset() {
        userID = nil; all = []; items = []; unreadCount = 0; highlightedIDs = []; failedSources = []; hasLoaded = false
    }

    private func applyVisibility() {
        guard let userID else { items = []; unreadCount = 0; return }
        items = NotificationRules.visible(all, dismissed: Set(state.dismissedIDs(userID: userID)))
        unreadCount = NotificationRules.unreadCount(items, lastSeen: state.lastSeen(userID: userID))
    }
}
