import Foundation

/// Regras de plano. Fonte da verdade: `profiles.user_type` no banco (igual a `usePlan.js`).
enum Plan {
    static let premiumTypes: Set<String> = ["premium", "premium_user", "comerciante_premium", "admin"]

    static func isPremium(_ userType: String?) -> Bool {
        guard let userType else { return false }
        return premiumTypes.contains(userType)
    }
}

/// Linha mínima de `profiles` usada pela sessão.
struct ProfileRow: Decodable {
    let userType: String?
    var fullName: String?

    enum CodingKeys: String, CodingKey {
        case userType = "user_type"
        case fullName = "full_name"
    }
}
