import CoreLocation
import Foundation
import Observation

enum CheckInOutcome: Equatable {
    case success(merchant: Merchant, xp: Int)
    case alreadyToday(merchant: Merchant)
    case tooFar(merchant: Merchant, meters: Int)
    case noLocation(weak: Bool)
    case invalidQR
    case notFound
    case failed
}

/// Check-in por QR Code do comércio: confere QR, presença (GPS) e 1 por local por dia; XP pelo servidor.
@MainActor
@Observable
final class CheckInViewModel {
    private(set) var outcome: CheckInOutcome?
    private(set) var isWorking = false

    private let repository: CheckInRepository
    private let xp: XPAwarding
    private let now: () -> Date

    init(repository: CheckInRepository, xp: XPAwarding, now: @escaping () -> Date = Date.init) {
        self.repository = repository; self.xp = xp; self.now = now
    }

    func reset() { outcome = nil }

    /// Início do dia em Itacaré (America/Bahia), igual ao "hoje" do usuário.
    func startOfToday() -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TideCalculator.timeZone
        return calendar.startOfDay(for: now())
    }

    func process(qr: String, userID: String, location: CLLocation?) async {
        guard !isWorking else { return }
        guard let merchantID = CheckInRules.merchantID(fromQR: qr) else { outcome = .invalidQR; return }
        isWorking = true
        defer { isWorking = false }
        do {
            guard let merchant = try await repository.merchant(id: merchantID) else { outcome = .notFound; return }
            switch CheckInRules.proximity(user: location, merchant: merchant.coordinate) {
            case .noLocation: outcome = .noLocation(weak: false); return
            case .weakSignal: outcome = .noLocation(weak: true); return
            case .noMerchantPoint: outcome = .failed; return
            case .tooFar(let meters): outcome = .tooFar(merchant: merchant, meters: meters); return
            case .ok: break
            }
            if try await repository.hasCheckedIn(userID: userID, merchantID: merchant.id, since: startOfToday()) {
                outcome = .alreadyToday(merchant: merchant)
                return
            }
            let checkInID = try await repository.create(userID: userID, merchantID: merchant.id)
            // O servidor confere que o check-in é seu e o primeiro do dia no local.
            let award = await xp.award(action: "CHECK_IN_FISICO", reference: checkInID)
            outcome = .success(merchant: merchant, xp: award.awarded ? award.amount : 0)
        } catch {
            outcome = .failed
        }
    }
}
