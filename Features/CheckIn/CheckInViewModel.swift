import CoreLocation
import Foundation
import Observation

enum CheckInOutcome: Equatable {
    case success(merchant: Merchant, xp: Int)
    case alreadyToday(merchant: Merchant)
    case tooFar(merchant: Merchant, meters: Int)
    case noLocation(weak: Bool)
    case invalidQR
    /// QR antigo, sem o código do local.
    case outdatedQR
    /// QR de fidelidade lido no check-in.
    case loyaltyQR
    /// Recusado pelo servidor, com o motivo escrito para o usuário.
    case rejected(String)
    case notFound
    case failed
}

/// Check-in por QR Code do comércio. O servidor confere o código do QR, a distância e 1 por local por dia; XP também é dele.
@MainActor
@Observable
final class CheckInViewModel {
    private(set) var outcome: CheckInOutcome?
    private(set) var isWorking = false

    private let repository: CheckInRepository
    private let xp: XPAwarding

    init(repository: CheckInRepository, xp: XPAwarding) {
        self.repository = repository; self.xp = xp
    }

    func reset() { outcome = nil }

    func process(qr: String, location: CLLocation?) async {
        guard !isWorking else { return }
        guard let scanned = ScannedQR(qr) else { outcome = .invalidQR; return }
        guard case let .checkIn(merchantID, code) = scanned else { outcome = .loyaltyQR; return }
        guard let token = code else { outcome = .outdatedQR; return }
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
            guard let location else { outcome = .noLocation(weak: false); return }
            let receipt = try await repository.register(merchantID: merchant.id, token: token, latitude: location.coordinate.latitude,
                                                        longitude: location.coordinate.longitude, accuracy: location.horizontalAccuracy)
            if receipt.alreadyToday { outcome = .alreadyToday(merchant: merchant); return }
            // O servidor confere que o check-in é seu e o primeiro do dia no local.
            let award = await xp.award(action: "CHECK_IN_FISICO", reference: receipt.id)
            outcome = .success(merchant: merchant, xp: award.awarded ? award.amount : 0)
        } catch {
            outcome = ServerMessage.text(from: error).map(CheckInOutcome.rejected) ?? .failed
        }
    }
}
