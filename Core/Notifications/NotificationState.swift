import Foundation

/// O que fica só no aparelho, por usuário: avisos dispensados, última abertura do painel e quando um aviso sem data apareceu.
protocol NotificationStateStoring: Sendable {
    func dismissedIDs(userID: String) -> [String]
    func saveDismissedIDs(_ ids: [String], userID: String)
    func lastSeen(userID: String) -> Date?
    func saveLastSeen(_ date: Date, userID: String)
    func firstSeen(id: String, userID: String, now: Date) -> Date
}

final class UserDefaultsNotificationState: NotificationStateStoring, @unchecked Sendable {
    private let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    private func key(_ name: String, _ userID: String) -> String { "notifications.\(name).\(userID.lowercased())" }

    func dismissedIDs(userID: String) -> [String] { defaults.stringArray(forKey: key("dismissed", userID)) ?? [] }

    func saveDismissedIDs(_ ids: [String], userID: String) {
        defaults.set(Array(ids.suffix(NotificationRules.maxDismissed)), forKey: key("dismissed", userID))
    }

    func lastSeen(userID: String) -> Date? {
        let t = defaults.double(forKey: key("lastSeen", userID))
        return t > 0 ? Date(timeIntervalSince1970: t) : nil
    }

    func saveLastSeen(_ date: Date, userID: String) { defaults.set(date.timeIntervalSince1970, forKey: key("lastSeen", userID)) }

    func firstSeen(id: String, userID: String, now: Date) -> Date {
        let k = key("firstSeen", userID)
        var dict = defaults.dictionary(forKey: k) as? [String: Double] ?? [:]
        if let t = dict[id] { return Date(timeIntervalSince1970: t) }
        dict[id] = now.timeIntervalSince1970
        if dict.count > NotificationRules.maxDismissed {
            dict = Dictionary(uniqueKeysWithValues: Array(dict.sorted { $0.value > $1.value }.prefix(NotificationRules.maxDismissed)))
        }
        defaults.set(dict, forKey: k)
        return now
    }
}

/// Memória apenas (testes e prints).
final class InMemoryNotificationState: NotificationStateStoring, @unchecked Sendable {
    private var dismissed: [String: [String]] = [:]
    private var seen: [String: Date] = [:]
    private var first: [String: Date] = [:]
    private let lock = NSLock()
    init() {}

    func dismissedIDs(userID: String) -> [String] { lock.withLock { dismissed[userID] ?? [] } }
    func saveDismissedIDs(_ ids: [String], userID: String) { lock.withLock { dismissed[userID] = Array(ids.suffix(NotificationRules.maxDismissed)) } }
    func lastSeen(userID: String) -> Date? { lock.withLock { seen[userID] } }
    func saveLastSeen(_ date: Date, userID: String) { lock.withLock { seen[userID] = date } }
    func firstSeen(id: String, userID: String, now: Date) -> Date {
        lock.withLock {
            let k = "\(userID)|\(id)"
            if let t = first[k] { return t }
            first[k] = now
            return now
        }
    }
}
