import Foundation
import SwiftUI

/// Abas da Atitude Positiva (web: `AtitudePositiva.jsx`).
enum AtitudeKind: String, CaseIterable, Identifiable {
    case ligas, projetos, votacoes, vaquinhas, campanhas

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ligas: "Ligas"
        case .projetos: "Projetos"
        case .votacoes: "Votações"
        case .vaquinhas: "Vaquinhas"
        case .campanhas: "Campanhas"
        }
    }

    var singular: String {
        switch self {
        case .ligas: "Liga"
        case .projetos: "Projeto"
        case .votacoes: "Votação"
        case .vaquinhas: "Vaquinha"
        case .campanhas: "Campanha"
        }
    }

    var symbol: String {
        switch self {
        case .ligas: "trophy.fill"
        case .projetos: "person.3.fill"
        case .votacoes: "checkmark.rectangle.stack.fill"
        case .vaquinhas: "heart.circle.fill"
        case .campanhas: "megaphone.fill"
        }
    }

    var tint: Color {
        switch self {
        case .ligas: Color(hex: 0x10B981)
        case .projetos: Color(hex: 0x0EA5E9)
        case .votacoes: Color(hex: 0xF59E0B)
        case .vaquinhas: Color(hex: 0xEC4899)
        case .campanhas: Color(hex: 0xEF4444)
        }
    }

    /// Tabelas do Supabase (iguais às do web).
    var table: String {
        switch self {
        case .ligas: "leagues"
        case .projetos: "projects"
        case .votacoes: "polls"
        case .vaquinhas: "crowdfundings"
        case .campanhas: "campaigns"
        }
    }

    var photoTable: String {
        switch self {
        case .ligas: "league_photos"
        case .projetos: "project_photos"
        case .votacoes: "poll_photos"
        case .vaquinhas: "crowdfunding_photos"
        case .campanhas: "campaign_photos"
        }
    }

    var photoForeignKey: String {
        switch self {
        case .ligas: "league_id"
        case .projetos: "project_id"
        case .votacoes: "poll_id"
        case .vaquinhas: "crowdfunding_id"
        case .campanhas: "campaign_id"
        }
    }

    /// Status que o web grava ao criar cada tipo.
    var defaultStatus: String {
        switch self {
        case .ligas: "Inscrições Abertas"
        case .votacoes: "Aberta"
        case .vaquinhas: "Arrecadando"
        case .projetos, .campanhas: "Ativo"
        }
    }
}

/// Linha comum às cinco tabelas (campos que não existem em uma delas ficam `nil`).
struct AtitudeItem: Identifiable, Hashable, Decodable {
    let id: String
    let title: String
    let description: String?
    let status: String?
    let bannerURL: URL?
    /// Liga: formato e vagas.
    let details: String?
    let prize: String?
    /// Projeto: área de atuação.
    let category: String?
    /// Votação: encerramento (`yyyy-MM-dd` ou ISO).
    let endDateText: String?

    enum CodingKeys: String, CodingKey {
        case id, title, description, status, details, prize, category
        case bannerURL = "banner_url", endDate = "end_date"
    }

    init(id: String, title: String, description: String? = nil, status: String? = nil, bannerURL: URL? = nil,
         details: String? = nil, prize: String? = nil, category: String? = nil, endDateText: String? = nil) {
        self.id = id; self.title = title; self.description = description; self.status = status; self.bannerURL = bannerURL
        self.details = details; self.prize = prize; self.category = category; self.endDateText = endDateText
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.lenientString(.id), let title = c.lenientString(.title) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "item incompleto")
        }
        self.id = id; self.title = title
        description = c.lenientString(.description)
        status = c.lenientString(.status)
        bannerURL = c.lenientString(.bannerURL).flatMap { URL(string: $0) }
        details = c.lenientString(.details)
        prize = c.lenientString(.prize)
        category = c.lenientString(.category)
        endDateText = c.lenientString(.endDate)
    }

    /// Encerramento como data (aceita `yyyy-MM-dd` ou ISO 8601).
    var endDate: Date? {
        guard let text = endDateText, text.count >= 10 else { return nil }
        return EventCalendar.date(from: String(text.prefix(10)))
    }
}

struct PollOption: Identifiable, Equatable {
    let id: String
    let text: String
}

struct PollVote: Equatable {
    let optionID: String
    let userID: String
}

/// Resultado de uma votação: contagens por opção (sem expor quem votou em quê).
struct PollTally: Equatable {
    let options: [PollOption]
    let votes: [PollVote]

    var total: Int { votes.count }
    func count(for option: PollOption) -> Int { votes.filter { $0.optionID == option.id }.count }
    func percent(for option: PollOption) -> Int { total == 0 ? 0 : Int((Double(count(for: option)) / Double(total) * 100).rounded()) }
    func myVote(_ userID: String?) -> String? { userID.flatMap { id in votes.first { $0.userID == id }?.optionID } }
}

enum PollRules {
    /// Votação aberta: status "Aberta" e, se houver data de encerramento, que ela ainda não tenha passado.
    static func isOpen(_ item: AtitudeItem, now: Date = Date()) -> Bool {
        guard (item.status ?? "Aberta") == "Aberta" else { return false }
        if let end = item.endDate {
            // Vale até o fim do dia de encerramento (fuso de Itacaré).
            let endOfDay = EventCalendar.calendar.date(byAdding: .day, value: 1, to: end) ?? end
            return now < endOfDay
        }
        return true
    }
}

struct LeagueAthlete: Identifiable, Equatable {
    let id: String
    let userID: String
    let name: String
    let chessUsername: String?
    let points: Int
    let wins: Int
    let losses: Int
    let avatarURL: URL?
}

enum LeagueJoinRules {
    /// Nick do Chess.com: letras, números, `_` e `-`, de 3 a 25 caracteres.
    static func cleanUsername(_ raw: String) -> String? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (3...25).contains(text.count), text.allSatisfy({ ($0.isASCII && ($0.isLetter || $0.isNumber)) || $0 == "_" || $0 == "-" }) else { return nil }
        return text
    }
}

enum LeagueMembership: Equatable {
    case none, pending, approved
}
