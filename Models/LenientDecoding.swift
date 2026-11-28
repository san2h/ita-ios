import Foundation

/// O schema das tabelas do Supabase não é versionado no app web; por isso os modelos da Home
/// decodificam de forma tolerante: campo ausente, nulo ou com tipo inesperado vira `nil`.
extension KeyedDecodingContainer {
    func lenientString(_ key: Key) -> String? {
        if let text = (try? decodeIfPresent(String.self, forKey: key)) ?? nil { return text }
        if let number = (try? decodeIfPresent(Int.self, forKey: key)) ?? nil { return String(number) }
        if let number = (try? decodeIfPresent(Double.self, forKey: key)) ?? nil {
            return number == number.rounded() ? String(Int(number)) : String(number)
        }
        return nil
    }

    func lenientInt(_ key: Key) -> Int? {
        if let number = (try? decodeIfPresent(Int.self, forKey: key)) ?? nil { return number }
        if let text = (try? decodeIfPresent(String.self, forKey: key)) ?? nil { return Int(text) }
        return nil
    }

    func lenientBool(_ key: Key) -> Bool? {
        if let flag = (try? decodeIfPresent(Bool.self, forKey: key)) ?? nil { return flag }
        if let text = (try? decodeIfPresent(String.self, forKey: key)) ?? nil { return text == "true" }
        return nil
    }
}

/// Decodifica um elemento sem derrubar o array inteiro se ele for inválido.
struct Lossy<Value: Decodable>: Decodable {
    let value: Value?

    init(from decoder: Decoder) throws {
        value = try? Value(from: decoder)
    }
}

/// Datas do Supabase: `timestamptz` ISO 8601 (com microssegundos) ou `date` (`yyyy-MM-dd`).
enum DateParsing {
    static func parse(_ text: String?) -> Date? {
        guard var text = text?.trimmingCharacters(in: .whitespaces), !text.isEmpty else { return nil }

        // O ISO8601DateFormatter só aceita 3 casas de fração; o Postgres devolve 6.
        if let range = text.range(of: #"\.\d+"#, options: .regularExpression) {
            let digits = text[range].dropFirst()
            let three = String(digits.prefix(3)).padding(toLength: 3, withPad: "0", startingAt: 0)
            text.replaceSubrange(range, with: "." + three)
        }
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFraction.date(from: text) { return date }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        if let date = plain.date(from: text) { return date }

        // "2026-11-28T03:40:54" (sem fuso) ou "2026-11-28": tratados como horário de Itacaré.
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TideCalculator.timeZone
        for format in ["yyyy-MM-dd'T'HH:mm:ss.SSS", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: text) { return date }
        }
        return nil
    }
}
