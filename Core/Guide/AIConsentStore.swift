import Foundation
import Observation

/// Consentimento para enviar perguntas e localização aproximada a provedores de IA de terceiros
/// (App Review Guidelines 5.1.2(i)). O aceite fica no aparelho e vale por versão do texto:
/// se o texto mudar, `currentVersion` sobe e o consentimento é pedido de novo.
@MainActor
@Observable
final class AIConsentStore {
    static let currentVersion = 1
    private static let key = "aiConsentVersion"

    private let defaults: UserDefaults
    private(set) var isGranted: Bool

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.isGranted = defaults.integer(forKey: Self.key) >= Self.currentVersion
    }

    func grant() {
        defaults.set(Self.currentVersion, forKey: Self.key)
        isGranted = true
    }

    func revoke() {
        defaults.removeObject(forKey: Self.key)
        isGranted = false
    }
}
