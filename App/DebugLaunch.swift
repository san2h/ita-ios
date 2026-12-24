import Foundation

/// Ganchos de inicialização usados pelo CI para tirar prints de cada tela.
/// Ex.: `xcrun simctl launch <udid> com.itacare.app -screenshotTab map`
///      `xcrun simctl launch <udid> com.itacare.app -screenshotScreen login`
/// (argumentos `-chave valor` viram entradas do UserDefaults automaticamente).
enum DebugLaunch {
    /// Telas isoladas que o CI fotografa além das abas.
    enum Screen: String, CaseIterable {
        case login
        case loginPhone
        case loginCode
        case register
        case registerCode
        case forgotPassword
        case onboardingPremium
        case onboardingFree
        case profileSignedOut
        case profileSignedIn
        case mapPins
        case mapDetail
        case mapList
        case guideConsent
        case guideChat
        case guideChatLoading
        case homeSample
        case homeEmpty
        case homeSampleBottom
        case profileDashboard
        case profileDashboardBottom
        case premiumSurf
        case premiumSurfBottom
        case premiumDelivery
        case deliveryActive
        case premiumLocked
        case premiumClubs
        case clubInfoPaid
        case clubChat
        case premiumServices
        case premiumRides
        case premiumMarket
        case premiumRentals
        case premiumSalve
        case threadChat
        case liveRides
        case friendWeb
        case checkInSuccess
        case checkInTooFar
        case quizLevels, eventsSample, eventDetail, atitudeSample, atitudePoll, atitudeLeague, adminSample, adminPlaces, adminClaims, adminFidelity, adminReceipts, notificationsBell, notificationsPanel, loyalty
        case welcome, welcomeBenefits, welcomeImpact, homeShortcuts, homeAd
    }

    /// Telas de fundo creme (a barra de status precisa ficar escura no print).
    static var prefersLight: Bool {
        switch screen {
        case .login, .loginPhone, .loginCode, .forgotPassword: true
        default: false
        }
    }

    static var initialTab: AppTab? {
        #if DEBUG
        guard let raw = UserDefaults.standard.string(forKey: "screenshotTab") else { return nil }
        return AppTab(rawValue: raw)
        #else
        return nil
        #endif
    }

    static var screen: Screen? {
        #if DEBUG
        guard let raw = UserDefaults.standard.string(forKey: "screenshotScreen") else { return nil }
        return Screen(rawValue: raw)
        #else
        return nil
        #endif
    }

    #if DEBUG
    /// Sessão fixa para prints que dependem de estar logado ou não.
    @MainActor
    static var previewSession: SessionStore? {
        switch screen {
        case .onboardingPremium: .preview(signedIn: true, userType: "premium_user", needsOnboarding: true)
        case .onboardingFree: .preview(signedIn: true, userType: "free", needsOnboarding: true)
        case .profileSignedIn, .profileDashboard, .profileDashboardBottom, .premiumSurf, .premiumSurfBottom,
             .premiumClubs, .clubInfoPaid, .clubChat, .threadChat:
            .preview(signedIn: true, userType: "premium_user")
        case .premiumServices, .premiumRides, .premiumMarket, .premiumRentals, .premiumSalve, .liveRides, .premiumDelivery, .deliveryActive, .friendWeb,
             .eventsSample, .eventDetail, .atitudeSample, .atitudePoll, .atitudeLeague, .adminSample, .adminPlaces, .adminClaims, .adminFidelity, .adminReceipts, .notificationsBell, .notificationsPanel, .loyalty:
            .preview(signedIn: true, userType: "premium_user", userID: UUID(uuidString: SampleClubRepository.me))
        case .premiumLocked: .preview(signedIn: true, userType: "free")
        case .homeSample, .homeSampleBottom, .homeAd, .homeShortcuts:
            .preview(signedIn: true, userType: "free", userID: UUID(uuidString: SampleClubRepository.me), fullName: "Marina Souza")
        case .none: nil
        default: .preview(signedIn: false)
        }
    }
    #endif
}
