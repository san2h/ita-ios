import CoreLocation
import Foundation
import Observation

struct MapPin: Identifiable {
    let merchant: Merchant
    let coordinate: CLLocationCoordinate2D
    var id: String { merchant.id }
}

struct MerchantListItem: Identifiable {
    let merchant: Merchant
    let distance: CLLocationDistance?
    var id: String { merchant.id }
}

@MainActor
@Observable
final class MapViewModel {
    enum Mode: String, CaseIterable {
        case map, list
    }

    enum Layer: String, CaseIterable, Identifiable {
        case standard = "Padrão"
        case satellite = "Satélite"
        var id: String { rawValue }
    }

    private(set) var merchants: [Merchant] = []
    var searchText = ""
    var selectedCategory = MerchantFilter.all
    var mode: Mode
    var layer: Layer = .standard
    var selectedMerchant: Merchant?

    private(set) var isLoading = true
    /// `true` quando a atualização falhou mas há dados salvos no aparelho.
    private(set) var isOffline = false
    /// Só preenchido quando falhou e não há nada salvo para mostrar.
    private(set) var loadError: String?

    private let repository: MerchantRepository
    private var preselectID: String?

    init(repository: MerchantRepository, mode: Mode = .map, preselectID: String? = nil) {
        self.repository = repository
        self.mode = mode
        self.preselectID = preselectID
    }

    var filtered: [Merchant] {
        MerchantFilter.apply(to: merchants, search: searchText, category: selectedCategory)
    }

    /// Só quem tem coordenadas válidas entra no mapa (igual ao web).
    var pins: [MapPin] {
        filtered.compactMap { merchant in
            merchant.coordinate.map { MapPin(merchant: merchant, coordinate: $0) }
        }
    }

    /// Lista ordenada por distância (quando há localização); sem distância vai para o fim, por nome.
    func listItems(from location: CLLocation?) -> [MerchantListItem] {
        filtered
            .map { MerchantListItem(merchant: $0, distance: $0.distance(from: location)) }
            .sorted { a, b in
                switch (a.distance, b.distance) {
                case let (x?, y?): return x < y
                case (_?, nil): return true
                case (nil, _?): return false
                default: return a.merchant.name.localizedCaseInsensitiveCompare(b.merchant.name) == .orderedAscending
                }
            }
    }

    /// Mostra primeiro o que está salvo no aparelho e atualiza em seguida.
    func load() async {
        if merchants.isEmpty {
            merchants = repository.cachedMerchants()
        }
        isLoading = merchants.isEmpty
        do {
            merchants = try await repository.fetchMerchants()
            isOffline = false
            loadError = nil
        } catch is CancellationError {
            // Troca de tela no meio da busca: não é falha.
        } catch {
            if merchants.isEmpty {
                loadError = "Não foi possível carregar os comércios. Verifique sua conexão."
            } else {
                isOffline = true
            }
        }
        isLoading = false
        applyPreselection()
    }

    private func applyPreselection() {
        guard let id = preselectID else { return }
        preselectID = nil
        selectedMerchant = merchants.first { $0.id == id }
    }
}
