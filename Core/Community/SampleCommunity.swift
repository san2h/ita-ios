#if DEBUG
import Foundation

/// Dados fictícios das seções comunitárias para os prints do CI (só DEBUG).
enum SampleCommunity {
    static let me = SampleClubRepository.me
    private static func date(_ minutes: Int) -> Date { Date().addingTimeInterval(Double(-minutes * 60)) }
    /// Dia fixo no futuro distante para as caronas nunca saírem da lista.
    static let rideDay = "2099-12-20"

    static let providers = [
        ServiceProvider(id: "s1", userID: "u2", name: "Aulas de surf com Beto", description: "Aulas para iniciantes e intermediários na Tiririca e na Prainha. Prancha e lycra inclusas.",
                        priceRange: "R$ 150 a R$ 250", pixKey: "beto@surf.com", rating: 4.8, reviewsCount: 23),
        ServiceProvider(id: "s2", userID: "u3", name: "Passeio de barco pelo rio de Contas", description: "Saída às 9h e às 14h, até 8 pessoas, com guia local.",
                        priceRange: "R$ 90 por pessoa", rating: 0, reviewsCount: 0),
        ServiceProvider(id: "s3", userID: "u4", name: "Garçom para a temporada", description: "Restaurante na Pituba, de terça a domingo, das 16h às 23h.",
                        priceRange: "R$ 1.900 + caixinha", isJob: true, jobType: .temporada),
    ]
    static let rides = [
        Ride(id: "r1", driverID: "u2", driverName: "Marina", origin: "Itacaré", destination: "Ilhéus", date: rideDay, time: "14:30", seats: 3, pricePerSeat: 35),
        Ride(id: "r2", driverID: "u3", driverName: "Caio", origin: "Itacaré", destination: "Salvador", date: rideDay, time: "06:00", seats: 2, pricePerSeat: 120),
        Ride(id: "r3", driverID: "u4", driverName: "Dani", origin: "Ilhéus", destination: "Itacaré", date: rideDay, time: "18:00", seats: 1, pricePerSeat: 0),
    ]
    static let products = [
        MarketProduct(id: "p1", sellerID: "u2", sellerName: "Marina", title: "Prancha 6'2 thruster", description: "Em ótimo estado, com quilhas.", price: 850, category: "esporte", condition: "seminovo"),
        MarketProduct(id: "p2", sellerID: "u3", sellerName: "Caio", title: "Bicicleta aro 29", price: 1200, category: "esporte", condition: "usado"),
        MarketProduct(id: "p3", sellerID: "u4", sellerName: "Dani", title: "Violão Giannini", description: "Troco por ukulele.", price: 0, category: "outro", condition: "usado", type: "troca"),
        MarketProduct(id: "p4", sellerID: "u2", sellerName: "Marina", title: "Cadeira de praia", price: 60, category: "casa", condition: "novo"),
    ]
    static let rentals = [
        Rental(id: "h1", hostID: "u2", hostName: "Marina", title: "Chalé na Tiririca com vista para o mar", description: "Chalé aconchegante a 5 min da praia, com varanda e rede.",
               propertyType: "chale", bedrooms: 2, beds: 3, bathrooms: 1, maxGuests: 5, pricePerNight: 380, address: "Praia da Tiririca",
               amenities: ["Wi-Fi", "Cozinha", "Vista para o mar"], rules: "Silêncio após as 22h.", hostBio: "Moro em Itacaré há 10 anos.", likesCount: 12),
        Rental(id: "h2", hostID: "u3", hostName: "Caio", title: "Quarto privativo no centro", propertyType: "quarto", bedrooms: 1, beds: 1, bathrooms: 1, maxGuests: 2, pricePerNight: 160, likesCount: 4),
    ]
    static let contacts = [
        SOSContact(relationID: "f1", contactID: "u2", name: "Marina", status: .accepted, senderID: nil),
        SOSContact(relationID: "f2", contactID: "u3", name: "Caio", status: .pending, senderID: "u3"),
        SOSContact(relationID: "f3", contactID: "u4", name: "Dani", status: .none, senderID: nil),
    ]
    static let alerts = [
        SafetyAlert(id: "a1", userID: "u2", userName: "Marina", title: "Preciso de Ajuda", description: "Carro atolado na estrada da Prainha.",
                    type: "stuck_car", urgency: .medium, latitude: -14.28, longitude: -38.99, createdAt: date(12), notifiedUserIDs: [me]),
    ]
    static let messages = [
        ThreadMessage(id: "m1", senderID: me, receiverID: "u2", content: "Olá! Tenho interesse nos seus serviços e gostaria de um orçamento.", createdAt: date(30), authorName: "Você"),
        ThreadMessage(id: "m2", senderID: "u2", receiverID: me, content: "Oi! Tenho aula amanhã às 8h, pode ser?", createdAt: date(25), authorName: "Beto"),
    ]
}

struct SampleServicesRepository: ServicesRepository {
    func providers() async throws -> [ServiceProvider] { SampleCommunity.providers }
    func save(_ draft: ServiceDraft, photoURLs: [String], userID: String, editingID: String?) async throws {}
    func delete(id: String) async throws {}
    func review(providerID: String, userID: String, userName: String, rating: Int, comment: String, editingID: String?) async throws {}
    func myReviews(userID: String) async throws -> [ServiceReview] { [] }
    func completedProviderIDs(userID: String) async throws -> Set<String> { ["s1"] }
}

struct SampleServiceCompletion: ServiceCompleting {
    func latest(providerID: String, clientID: String) async throws -> ServiceAttendance? { ServiceAttendance(clientConfirmed: false, providerConfirmed: true) }
    func markDone(providerID: String, clientID: String?) async throws {}
}

struct SampleRidesRepository: RidesRepository {
    func openRides() async throws -> [Ride] { SampleCommunity.rides }
    func create(_ draft: RideDraft, driverID: String, driverName: String) async throws -> String? { nil }
    func close(id: String) async throws {}
}

struct SampleMarketRepository: MarketRepository {
    func products() async throws -> [MarketProduct] { SampleCommunity.products }
    func create(_ draft: MarketProductDraft, imageURL: String?, sellerID: String, sellerName: String) async throws {}
    func delete(id: String) async throws {}
}

struct SampleRentalsRepository: RentalsRepository {
    func rentals() async throws -> [Rental] { SampleCommunity.rentals }
    func save(_ draft: RentalDraft, photoURLs: [String], hostID: String, hostName: String, editingID: String?) async throws -> String? { nil }
    func delete(id: String) async throws {}
    func isLiked(rentalID: String, userID: String) async throws -> Bool { false }
    func isFollowing(rentalID: String, userID: String) async throws -> Bool { false }
    func setLiked(_ liked: Bool, rental: Rental, userID: String) async throws {}
    func setFollowing(_ following: Bool, rental: Rental, userID: String) async throws {}
}

struct SampleThreadRepository: ThreadRepository {
    func messages(kind: ListingKind, threadID: String, userID: String) async throws -> [ThreadMessage] { SampleCommunity.messages }
    func send(kind: ListingKind, threadID: String, senderID: String, receiverID: String?, content: String, imageURL: String?) async throws {}
}

struct SampleSalveRepository: SalveRepository {
    func contacts(userID: String) async throws -> [SOSContact] { SampleCommunity.contacts }
    func setStatus(_ status: SOSContact.Status, senderID: String?, userID: String, contactID: String) async throws {}
    func alerts() async throws -> [SafetyAlert] { SampleCommunity.alerts }
    func create(level: SOSLevel, description: String, latitude: Double?, longitude: Double?, user: (id: String, name: String), notified: [String]) async throws {}
    func resolve(alertID: String) async throws {}
}

struct SampleMediaUploader: MediaUploading {
    func upload(jpeg: Data, folder: String) async throws -> String { "https://example.invalid/sample.jpg" }
}

@MainActor
final class SampleLiveRidesChannel: LiveRidesChannel {
    static let people = [
        LiveParticipant(userId: "sample-1", name: "Marcos (motorista)", type: .driver, lat: -14.2790, lng: -38.9965),
        LiveParticipant(userId: "sample-2", name: "Ana (passageira)", type: .passenger, lat: -14.2776, lng: -38.9949)
    ]
    func join(userID: String) async -> AsyncStream<[LiveParticipant]> {
        AsyncStream { continuation in continuation.yield(Self.people) }
    }
    func publish(_ me: LiveParticipant) async {}
    func stopPublishing() async {}
    func leave() async {}
}

extension CommunityHub {
    static func sample(delivery: DeliveryViewModel? = nil) -> CommunityHub {
        let moderation = CommunityModeration(repository: SampleModerationRepository())
        let threads = SampleThreadRepository()
        let uploader = SampleMediaUploader()
        let xp = SampleXPService()
        // "Agora" fixo para o filtro de alertas recentes não esvaziar a lista no dia do print.
        return CommunityHub(
            services: ServicesViewModel(repository: SampleServicesRepository(), threads: threads, uploader: uploader, xp: xp, moderation: moderation),
            rides: RidesViewModel(repository: SampleRidesRepository(), threads: threads, xp: xp, moderation: moderation),
            market: MarketViewModel(repository: SampleMarketRepository(), uploader: uploader, moderation: moderation),
            rentals: RentalsViewModel(repository: SampleRentalsRepository(), uploader: uploader, xp: xp, moderation: moderation),
            salve: SalveViewModel(repository: SampleSalveRepository(), xp: xp, moderation: moderation),
            live: LiveRidesViewModel(channel: SampleLiveRidesChannel(), xp: xp, moderation: moderation),
            delivery: delivery ?? DeliveryViewModel(repository: SampleDeliveryRepository(), xp: xp),
            moderation: moderation, threads: threads, uploader: uploader, completion: SampleServiceCompletion())
    }
}
#endif
