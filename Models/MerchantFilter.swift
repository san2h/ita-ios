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

    /// Mesmos 14 chips do web (CATEGORIES), com SF Symbols no lugar dos ícones Lucide.
    static let chips: [CategoryChip] = [
        CategoryChip(id: all, label: "Todos", symbol: "map.fill"),
        CategoryChip(id: "Praias", label: "Praias", symbol: "beach.umbrella.fill"),
        CategoryChip(id: "Restaurantes", label: "Restaurantes", symbol: "fork.knife"),
        CategoryChip(id: "Pizzarias", label: "Pizzarias", symbol: "fork.knife.circle.fill"),
        CategoryChip(id: "Açaí", label: "Açaí", symbol: "takeoutbag.and.cup.and.straw.fill"),
        CategoryChip(id: "Café", label: "Cafés", symbol: "cup.and.saucer.fill"),
        CategoryChip(id: "Cultura", label: "Cultura", symbol: "building.columns.fill"),
        CategoryChip(id: "Hospedagem", label: "Hospedagem", symbol: "bed.double.fill"),
        CategoryChip(id: "Mercados", label: "Mercados", symbol: "cart.fill"),
        CategoryChip(id: "Academia", label: "Academias", symbol: "dumbbell.fill"),
        CategoryChip(id: "Postos", label: "Postos", symbol: "fuelpump.fill"),
        CategoryChip(id: "Oficinas", label: "Oficinas", symbol: "wrench.and.screwdriver.fill"),
        CategoryChip(id: "Reforma", label: "Construção", symbol: "hammer.fill"),
        CategoryChip(id: "Polícia", label: "Segurança", symbol: "shield.lefthalf.filled"),
    ]

    /// Chip correspondente a uma categoria escrita pelo Guia IA ("Acai", "cafes", "Restaurantes"…),
    /// ignorando acentos e maiúsculas. `nil` quando não existe (o mapa abre sem filtro).
    static func chipID(for category: String) -> String? {
        let wanted = category.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !wanted.isEmpty else { return nil }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        return chips.first { chip in
            chip.id != all && (
                chip.id.compare(wanted, options: options) == .orderedSame
                || chip.label.compare(wanted, options: options) == .orderedSame
            )
        }?.id
    }

    static func apply(to merchants: [Merchant], search: String, category: String) -> [Merchant] {
        let term = search.trimmingCharacters(in: .whitespacesAndNewlines)
        if !term.isEmpty {
            return merchants.filter { contains($0.name, term) || contains($0.category, term) }
        }
        if category != all {
            return merchants.filter { contains($0.category, category) }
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
