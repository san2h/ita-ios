import CoreLocation
import Foundation

/// Comércio / local da tabela `merchants`.
///
/// A decodificação é tolerante: o schema da tabela não está versionado no app web, então campos
/// ausentes, nulos ou com tipo inesperado (ex.: latitude como texto, id numérico) viram `nil`
/// em vez de derrubar a lista inteira.
struct Merchant: Identifiable, Hashable, Codable {
    let id: String
    var name: String
    var category: String?
    var address: String?
    var latitude: Double?
    var longitude: Double?
    var isPartner: Bool
    // Candidatos a logo, na mesma ordem do MapExplore.jsx:
    // image_url || logo_url || logo || avatar_url || imagem
    var imageURL: String?
    var logoURL: String?
    var logo: String?
    var avatarURL: String?
    var imagem: String?
    /// Foto de capa da página do comércio.
    var bannerURL: String?

    enum CodingKeys: String, CodingKey {
        case id, name, category, address, latitude, longitude
        case isPartner = "is_partner"
        case imageURL = "image_url"
        case logoURL = "logo_url"
        case logo
        case avatarURL = "avatar_url"
        case imagem
        case bannerURL = "banner_url"
    }

    init(
        id: String,
        name: String,
        category: String? = nil,
        address: String? = nil,
        latitude: Double? = nil,
        longitude: Double? = nil,
        isPartner: Bool = false,
        imageURL: String? = nil,
        logoURL: String? = nil,
        logo: String? = nil,
        avatarURL: String? = nil,
        imagem: String? = nil,
        bannerURL: String? = nil
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.address = address
        self.latitude = latitude
        self.longitude = longitude
        self.isPartner = isPartner
        self.imageURL = imageURL
        self.logoURL = logoURL
        self.logo = logo
        self.avatarURL = avatarURL
        self.imagem = imagem
        self.bannerURL = bannerURL
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = Self.decodeID(c) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "Comércio sem id")
        }
        self.id = id
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        category = try? c.decodeIfPresent(String.self, forKey: .category)
        address = try? c.decodeIfPresent(String.self, forKey: .address)
        latitude = Self.decodeDouble(c, .latitude)
        longitude = Self.decodeDouble(c, .longitude)
        isPartner = (try? c.decodeIfPresent(Bool.self, forKey: .isPartner)) ?? false
        imageURL = try? c.decodeIfPresent(String.self, forKey: .imageURL)
        logoURL = try? c.decodeIfPresent(String.self, forKey: .logoURL)
        logo = try? c.decodeIfPresent(String.self, forKey: .logo)
        avatarURL = try? c.decodeIfPresent(String.self, forKey: .avatarURL)
        imagem = try? c.decodeIfPresent(String.self, forKey: .imagem)
        bannerURL = try? c.decodeIfPresent(String.self, forKey: .bannerURL)
    }

    private static func decodeID(_ c: KeyedDecodingContainer<CodingKeys>) -> String? {
        if let text = try? c.decode(String.self, forKey: .id), !text.isEmpty { return text }
        if let number = try? c.decode(Int.self, forKey: .id) { return String(number) }
        return nil
    }

    private static func decodeDouble(_ c: KeyedDecodingContainer<CodingKeys>, _ key: CodingKeys) -> Double? {
        if let value = try? c.decodeIfPresent(Double.self, forKey: key) { return value }
        if let text = try? c.decodeIfPresent(String.self, forKey: key) {
            return Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
        }
        return nil
    }

    // MARK: Derivados

    /// Igual ao web: `!place.latitude || !place.longitude` → fora do mapa (inclui 0).
    var coordinate: CLLocationCoordinate2D? {
        guard let latitude, let longitude, latitude != 0, longitude != 0 else { return nil }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var usesLargePin: Bool {
        MerchantCategory.usesLargePin(category: category, isPartner: isPartner)
    }

    var style: CategoryStyle {
        MerchantCategory.style(for: category)
    }

    var resolvedLogoURL: URL? {
        MerchantImage.url(from: [imageURL, logoURL, logo, avatarURL, imagem])
    }

    /// Mesma regra do `handleOpenDetails` do web: praias e cultura → /place, demais → /merchant.
    var webPageURL: URL? {
        let route = ["praias", "cultura"].contains(MerchantCategory.normalized(category)) ? "place" : "merchant"
        return URL(string: "\(AppConfig.webBaseURL.absoluteString)/\(route)/\(id)")
    }

    func distance(from location: CLLocation?) -> CLLocationDistance? {
        guard let location, let coordinate else { return nil }
        return location.distance(from: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude))
    }
}

/// Decodifica um elemento sem derrubar o array inteiro se ele for inválido.
struct LossyMerchant: Decodable {
    let value: Merchant?

    init(from decoder: Decoder) throws {
        value = try? Merchant(from: decoder)
    }
}

/// Resolução de logo/foto: mesma lógica do MapExplore.jsx.
enum MerchantImage {
    /// Primeiro candidato não vazio. Se não começar com `http`, é caminho no bucket público `merchants`.
    static func url(from candidates: [String?]) -> URL? {
        guard let raw = candidates
            .compactMap({ $0?.trimmingCharacters(in: .whitespacesAndNewlines) })
            .first(where: { !$0.isEmpty })
        else { return nil }

        let full: String
        if raw.hasPrefix("http") {
            full = raw
        } else {
            full = AppConfig.merchantsBucketURL.absoluteString + raw.drop(while: { $0 == "/" })
        }
        return URL(string: encodeURI(full))
    }

    /// Equivalente ao `encodeURI` do JavaScript (mantém `% # ? & = :` etc.; codifica espaços e acentos).
    static func encodeURI(_ string: String) -> String {
        let allowed = CharacterSet(
            charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.!~*'();/?:@&=+$,#%"
        )
        return string.addingPercentEncoding(withAllowedCharacters: allowed) ?? string
    }
}
