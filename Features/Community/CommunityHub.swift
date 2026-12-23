import Foundation
import Observation
import Supabase

/// Dependências das seções comunitárias do +iTA (Serviços, Caronas, Mercado, BnB e Salve!).
@MainActor
final class CommunityHub {
    let services: ServicesViewModel
    let rides: RidesViewModel
    let market: MarketViewModel
    let rentals: RentalsViewModel
    let salve: SalveViewModel
    let liveRides: LiveRidesViewModel
    let delivery: DeliveryViewModel
    let moderation: CommunityModeration
    let threads: ThreadRepository
    let uploader: MediaUploading
    let completion: ServiceCompleting?

    init(services: ServicesViewModel, rides: RidesViewModel, market: MarketViewModel, rentals: RentalsViewModel, salve: SalveViewModel,
         live: LiveRidesViewModel, delivery: DeliveryViewModel, moderation: CommunityModeration, threads: ThreadRepository, uploader: MediaUploading,
         completion: ServiceCompleting? = nil) {
        self.completion = completion
        self.services = services; self.rides = rides; self.market = market; self.rentals = rentals; self.salve = salve; self.liveRides = live; self.delivery = delivery
        self.moderation = moderation; self.threads = threads; self.uploader = uploader
    }

    static func live(client: SupabaseClient) -> CommunityHub {
        let moderation = CommunityModeration(repository: SupabaseModerationRepository(client: client))
        let threads = SupabaseThreadRepository(client: client)
        let uploader = SupabaseMediaUploader(client: client)
        let xp = SupabaseXPService(client: client)
        return CommunityHub(
            services: ServicesViewModel(repository: SupabaseServicesRepository(client: client), threads: threads, uploader: uploader, xp: xp, moderation: moderation),
            rides: RidesViewModel(repository: SupabaseRidesRepository(client: client), threads: threads, xp: xp, moderation: moderation),
            market: MarketViewModel(repository: SupabaseMarketRepository(client: client), uploader: uploader, moderation: moderation),
            rentals: RentalsViewModel(repository: SupabaseRentalsRepository(client: client), uploader: uploader, xp: xp, moderation: moderation),
            salve: SalveViewModel(repository: SupabaseSalveRepository(client: client), xp: xp, moderation: moderation),
            live: LiveRidesViewModel(channel: SupabaseLiveRidesChannel(client: client), xp: xp, moderation: moderation),
            delivery: DeliveryViewModel(repository: SupabaseDeliveryRepository(client: client), xp: xp),
            moderation: moderation, threads: threads, uploader: uploader, completion: SupabaseServiceCompletion(client: client))
    }

    func chat(for route: ChatRoute, userID: String) -> ThreadChatViewModel {
        ThreadChatViewModel(route: route, userID: userID, repository: threads, uploader: uploader, moderation: moderation, completion: completion)
    }
}
