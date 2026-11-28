import Foundation

/// Ganchos de inicialização usados pelo CI para tirar prints de cada tela.
/// Ex.: `xcrun simctl launch <udid> com.itacare.app -screenshotTab map`
/// (argumentos `-chave valor` viram entradas do UserDefaults automaticamente).
enum DebugLaunch {
    static var initialTab: AppTab? {
        #if DEBUG
        guard let raw = UserDefaults.standard.string(forKey: "screenshotTab") else { return nil }
        return AppTab(rawValue: raw)
        #else
        return nil
        #endif
    }
}
