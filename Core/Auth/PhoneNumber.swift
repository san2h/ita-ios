import Foundation

enum PhoneNumber {
    /// Normaliza para E.164 com a mesma regra do app web (Login.jsx):
    /// se não começar com "+", assume Brasil (+55) e mantém só os dígitos.
    static func e164(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("+") { return trimmed }
        return "+55" + trimmed.filter(\.isNumber)
    }
}
