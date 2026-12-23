import Foundation

struct CategoryChip: Identifiable, Hashable {
    let id: String
    let label: String
    let symbol: String
}

/// Busca e filtro por categoria. Mesma regra do `filteredPlaces` do MapExplore.jsx:
/// se há texto na busca, ele decide (a categoria selecionada é ignorada);
/// senão filtra pela categoria; senão mostra tudo.
/// Diferença intencional: a comparação ignora acentos ("acai" encontra "Açaí").
enum MerchantFilter {
    static let all = "Todos"

    /// Mesmas categorias do Android (`categorias.js`).
    static let chips: [CategoryChip] = [CategoryChip(id: all, label: "Todos", symbol: "map.fill")]
        + MerchantCategory.groups.map { CategoryChip(id: $0.id, label: $0.label, symbol: $0.symbol) }

    /// Chip correspondente a uma categoria escrita pelo Guia IA ("Acai", "cafes", "pousada"…).
    /// `nil` quando não existe (o mapa abre sem filtro).
    static func chipID(for category: String) -> String? {
        MerchantCategory.groups.first { $0.label.compare(category.trimmingCharacters(in: .whitespacesAndNewlines),
                                                         options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }?.id
            ?? MerchantCategory.groups(for: category).first?.id
    }

    static func apply(to merchants: [Merchant], search: String, category: String) -> [Merchant] {
        let term = search.trimmingCharacters(in: .whitespacesAndNewlines)
        if !term.isEmpty {
            return merchants.filter { contains($0.name, term) || contains($0.category, term) }
        }
        if category != all {
            return merchants.filter { MerchantCategory.belongs($0.category, to: category) }
        }
        return merchants
    }

    private static func contains(_ haystack: String?, _ needle: String) -> Bool {
        guard let haystack else { return false }
        return haystack.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }
}

enum DistanceFormatter {
    /// "350 m", "1,2 km", "12 km" (vírgula decimal, como no Brasil).
    static func text(meters: Double) -> String {
        if meters < 1000 {
            return "\(Int((meters / 10).rounded() * 10)) m"
        }
        let km = meters / 1000
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "pt_BR")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = km < 10 ? 1 : 0
        return (formatter.string(from: NSNumber(value: km)) ?? "\(Int(km))") + " km"
    }
}
