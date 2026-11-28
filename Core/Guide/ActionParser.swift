import Foundation

/// Ação inline sugerida pelo Guia IA (tags `[PREVIEW:rota|texto]`, `[NAV:rota|texto]`, `[MAP:categoria|texto]`).
enum GuideAction: Equatable {
    case preview(path: String, label: String)
    case nav(path: String, label: String)
    case map(category: String, label: String)

    var label: String {
        switch self {
        case let .preview(_, label), let .nav(_, label), let .map(_, label): label
        }
    }
}

/// Pedaço da resposta do Guia: texto corrido ou uma ação (botão).
enum GuideContentPart: Equatable {
    case text(String)
    case action(GuideAction)
}

/// Port de `renderizarConteudo` (GuiaIA.jsx).
///
/// REGRA INTOCÁVEL (CLAUDE.md #1): LLMs injetam caracteres invisíveis (zero-width) e a barra
/// vertical full-width `｜`. Por isso o texto é sanitizado com `[\u200B-\u200D\uFEFF]` e o padrão
/// é exatamente `\[(PREVIEW|NAV|MAP):([^|\]｜]+)[|｜]([^\]]+)\]`. Não simplificar.
enum ActionParser {
    static let invisibleCharactersPattern = #"[\u200B-\u200D\uFEFF]"#
    static let tagPattern = #"\[(PREVIEW|NAV|MAP):([^|\]｜]+)[|｜]([^\]]+)\]"#

    private static let invisibleCharacters = try! NSRegularExpression(pattern: invisibleCharactersPattern)
    private static let tag = try! NSRegularExpression(pattern: tagPattern)

    static func sanitize(_ text: String) -> String {
        let range = NSRange(text.startIndex..., in: text)
        return invisibleCharacters.stringByReplacingMatches(in: text, range: range, withTemplate: "")
    }

    static func parse(_ rawText: String) -> [GuideContentPart] {
        let text = sanitize(rawText)
        let nsText = text as NSString
        var parts: [GuideContentPart] = []
        var cursor = 0

        for match in tag.matches(in: text, range: NSRange(location: 0, length: nsText.length)) {
            if match.range.location > cursor {
                let before = nsText.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
                if !before.isEmpty { parts.append(.text(before)) }
            }
            let kind = nsText.substring(with: match.range(at: 1))
            let target = nsText.substring(with: match.range(at: 2)).trimmingCharacters(in: .whitespacesAndNewlines)
            let label = nsText.substring(with: match.range(at: 3)).trimmingCharacters(in: .whitespacesAndNewlines)
            switch kind {
            case "PREVIEW": parts.append(.action(.preview(path: target, label: label)))
            case "NAV": parts.append(.action(.nav(path: target, label: label)))
            default: parts.append(.action(.map(category: target, label: label)))
            }
            cursor = match.range.location + match.range.length
        }
        if cursor < nsText.length {
            parts.append(.text(nsText.substring(from: cursor)))
        }
        return parts
    }

    /// Só o texto (sem tags) — usado ao copiar e ao falar.
    static func plainText(_ rawText: String) -> String {
        parse(rawText).compactMap { part -> String? in
            if case let .text(value) = part { return value }
            return nil
        }.joined()
    }
}

/// Port de `limparTextoParaFala` (GuiaIA.jsx): remove tags, markdown e emojis antes do TTS.
enum SpeechTextCleaner {
    static let maxCharacters = 2500

    private static let rules: [(NSRegularExpression, String)] = {
        let patterns: [(String, String)] = [
            (#"\\?\[\s*(NAV|PREVIEW|MAP)\s*:[^\]]+\\?\]"#, ""),
            (#"[*_`#>]"#, ""),
            (#"\[([^\]]+)\]\([^)]+\)"#, "$1"),
            (#"[\x{1F600}-\x{1F64F}\x{1F300}-\x{1F5FF}\x{1F680}-\x{1F6FF}\x{2600}-\x{26FF}]"#, ""),
            (#"\s+"#, " "),
        ]
        return patterns.map { (try! NSRegularExpression(pattern: $0.0, options: [.caseInsensitive]), $0.1) }
    }()

    static func clean(_ text: String) -> String {
        var result = ActionParser.sanitize(text)
        for (regex, template) in rules {
            result = regex.stringByReplacingMatches(
                in: result, range: NSRange(result.startIndex..., in: result), withTemplate: template
            )
        }
        result = result.trimmingCharacters(in: .whitespacesAndNewlines)
        return String(result.prefix(maxCharacters))
    }
}
