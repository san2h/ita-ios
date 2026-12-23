import Foundation

/// QR Codes do +iTACARÉ com código secreto do local: `/checkin/<id>?t=<código>` e `/fiel/<id>?t=<código>`.
enum ScannedQR: Equatable {
    case checkIn(merchantID: String, token: String?)
    case loyalty(merchantID: String, token: String?)

    init?(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= 300, let parts = Self.pathParts(text), parts.path.count == 2,
              let id = Self.validID(parts.path[1]) else { return nil }
        switch parts.path[0].lowercased() {
        case "checkin": self = .checkIn(merchantID: id, token: parts.token)
        case "fiel": self = .loyalty(merchantID: id, token: parts.token)
        default: return nil
        }
    }

    /// Caminho e código `t` de um link, só se for de um endereço nosso.
    static func pathParts(_ text: String) -> (path: [String], token: String?)? {
        let withScheme = text.contains("://") ? text : "https://\(text)"
        guard let components = URLComponents(string: withScheme), ["https", "http"].contains(components.scheme?.lowercased() ?? ""),
              let host = components.host?.lowercased(), AppConfig.qrHosts.contains(host) else { return nil }
        let token = components.queryItems?.first { $0.name == "t" }?.value
        let valid = token.flatMap { $0.range(of: "^[A-Za-z0-9_-]{16,80}$", options: .regularExpression) != nil ? $0 : nil }
        return (components.path.split(separator: "/").map(String.init), valid)
    }

    static func validID(_ id: String) -> String? {
        guard !id.isEmpty, id.count <= 64, id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }) else { return nil }
        return id.lowercased()
    }
}
