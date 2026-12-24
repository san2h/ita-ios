import Foundation
import Observation
import Supabase

/// Estado da sessão do usuário, alimentado pelo `authStateChanges` do Supabase.
/// O app funciona sem login (visitante); telas que exigem conta consultam `state`.
@MainActor
@Observable
final class SessionStore {
    enum State: Equatable {
        case loading
        case signedOut
        case signedIn
    }

    private(set) var state: State = .loading
    private(set) var userID: UUID?
    private(set) var email: String?
    private(set) var phone: String?
    private(set) var userType: String?
    private(set) var fullName: String?
    /// Causa de a leitura de `profiles` ter falhado (para o usuário entender por que está sem Premium).
    private(set) var profileError: String?
    /// Mesma regra do ProtectedRoute.jsx: logado e `user_metadata.onboarded !== true`.
    private(set) var needsOnboarding = false

    var isPremium: Bool { Plan.isPremium(userType) }
    var displayName: String { email ?? phone ?? "Usuário" }
    /// Nome provisório para o Perfil enquanto `profiles.full_name` está vazio (parte local do e-mail, como no web).
    var accountName: String? {
        if let email, let local = email.split(separator: "@").first, !local.isEmpty { return String(local) }
        return nil
    }

    /// Primeiro nome para a saudação da Home.
    var firstName: String? { Self.firstName(from: fullName) }

    static func firstName(from fullName: String?) -> String? {
        fullName?.split(whereSeparator: \.isWhitespace).first.map(String.init)
    }

    private static func metadataName(_ metadata: [String: AnyJSON]) -> String? {
        for key in ["full_name", "name"] {
            if case let .string(value)? = metadata[key], !value.trimmingCharacters(in: .whitespaces).isEmpty { return value }
        }
        return nil
    }

    private let client: SupabaseClient?
    private var listenTask: Task<Void, Never>?

    init(client: SupabaseClient?) {
        self.client = client
    }

    func start() {
        guard listenTask == nil, let client else { return }
        let changes = client.auth.authStateChanges
        listenTask = Task { [weak self] in
            for await change in changes {
                await self?.apply(session: change.session)
            }
        }
    }

    func apply(session: Session?) async {
        guard let session, !session.isExpired else {
            reset()
            return
        }
        let user = session.user
        userID = user.id
        email = user.email
        phone = user.phone
        needsOnboarding = Self.needsOnboarding(metadata: user.userMetadata)
        fullName = Self.metadataName(user.userMetadata)
        state = .signedIn
        await refreshProfile()
    }

    func refreshProfile() async {
        guard let client, let userID else { return }
        for attempt in 0..<2 {
            do {
                let rows: [ProfileRow] = try await client
                    .from("profiles")
                    .select("user_type, full_name")
                    .eq("id", value: userID.uuidString.lowercased())
                    .limit(1)
                    .execute()
                    .value
                userType = rows.first?.userType ?? "free"
                if let name = rows.first?.fullName, !name.trimmingCharacters(in: .whitespaces).isEmpty { fullName = name }
                profileError = nil
                return
            } catch {
                profileError = ErrorDetail.text(error)
                if attempt == 0 { try? await Task.sleep(nanoseconds: 1_000_000_000) }
            }
        }
        // Falhou duas vezes: mantém o tipo já conhecido (não rebaixa um Premium por uma falha de rede).
        if userType == nil { userType = "free" }
    }

    func markOnboarded() {
        needsOnboarding = false
    }

    static func needsOnboarding(metadata: [String: AnyJSON]) -> Bool {
        let flag: Bool?
        if case let .bool(value)? = metadata["onboarded"] { flag = value } else { flag = nil }
        return needsOnboarding(onboardedFlag: flag)
    }

    /// `true` a menos que `onboarded` seja exatamente `true` (campo ausente também exige onboarding).
    static func needsOnboarding(onboardedFlag: Bool?) -> Bool {
        onboardedFlag != true
    }

    private func reset() {
        state = .signedOut
        userID = nil
        email = nil
        phone = nil
        userType = nil
        fullName = nil
        profileError = nil
        needsOnboarding = false
    }

    #if DEBUG
    /// Estado fixo para prints e previews.
    static func preview(signedIn: Bool, userType: String? = "free", needsOnboarding: Bool = false, userID: UUID? = nil, fullName: String? = nil) -> SessionStore {
        let store = SessionStore(client: nil)
        store.state = signedIn ? .signedIn : .signedOut
        store.email = signedIn ? "visitante@itacare.app" : nil
        store.userType = signedIn ? userType : nil
        store.needsOnboarding = needsOnboarding
        store.userID = signedIn ? userID : nil
        store.fullName = fullName
        return store
    }
    #endif
}
