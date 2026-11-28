import SwiftUI

extension Color {
    /// Cria uma cor a partir de um hex RGB (ex.: `0x10B981`).
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }

    // MARK: Tokens da marca (tailwind.config.js do app web)

    /// Verde +iTACARÉ (`primary` / emerald-500).
    static let brand = Color(hex: 0x10B981)
    /// Azul (`secondary` / sky-500).
    static let brandSecondary = Color(hex: 0x0EA5E9)
    /// Teal usado nos gradientes do Premium.
    static let brandTeal = Color(hex: 0x14B8A6)
    /// Borda dourada dos pinos de parceiros.
    static let partnerGold = Color(hex: 0xFBBF24)
    /// Borda ciano dos pinos públicos.
    static let publicCyan = Color(hex: 0x22D3EE)

    static let brandGradient = LinearGradient(
        colors: [.brand, .brandTeal, .brandSecondary],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}
