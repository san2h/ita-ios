import SwiftUI

/// Telas abertas pelos atalhos da Home que não ficam dentro do +iTA (abertas a todos, sem plano).
enum StandaloneScreen: String, Identifiable {
    case events, quiz, atitude, loyalty

    var id: String { rawValue }

    init?(actionID: String) {
        switch actionID {
        case "events": self = .events
        case "games": self = .quiz
        case "atitude": self = .atitude
        case "loyalty": self = .loyalty
        default: return nil
        }
    }
}

struct StandaloneContainer: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss
    let screen: StandaloneScreen

    var body: some View {
        content
            .overlay(alignment: .topTrailing) {
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill").font(.title2).symbolRenderingMode(.hierarchical)
                        .padding(12)
                }
                .accessibilityLabel("Fechar")
            }
    }

    @ViewBuilder private var content: some View {
        switch screen {
        case .events: EventsView(model: environment.events)
        case .quiz: NavigationStack { QuizView() }
        case .atitude: AtitudeView(model: environment.atitude)
        case .loyalty: LoyaltyView(model: environment.loyalty)
        }
    }
}
