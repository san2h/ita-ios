import SwiftUI

/// Resultado do check-in (equivale à tela "Missão +iTA concluída" do web).
struct CheckInResultView: View {
    let outcome: CheckInOutcome
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: symbol).font(.system(size: 64)).foregroundStyle(tint)
                .padding(26).background(tint.opacity(0.15), in: Circle())
                .accessibilityHidden(true)
            Text(title).font(.play(.title, bold: true)).multilineTextAlignment(.center)
            Text(message).font(.play(.body)).multilineTextAlignment(.center).foregroundStyle(.secondary).padding(.horizontal, 24)
            if case .success(_, let xp) = outcome, xp > 0 {
                Label("+\(xp) XP", systemImage: "bolt.fill")
                    .font(.play(.title2, bold: true)).foregroundStyle(.black)
                    .padding(.horizontal, 22).padding(.vertical, 10).background(Color.yellow, in: Capsule())
            }
            Spacer()
            Button("Fechar", action: onClose).buttonStyle(.brandPrimary).padding(.horizontal, 24).padding(.bottom, 12)
        }
        .padding()
    }

    private var tint: Color {
        switch outcome {
        case .success: .green
        case .alreadyToday: .blue
        default: .orange
        }
    }

    private var symbol: String {
        switch outcome {
        case .success: "checkmark.seal.fill"
        case .alreadyToday: "clock.badge.checkmark.fill"
        case .tooFar, .noLocation: "location.slash.fill"
        default: "exclamationmark.triangle.fill"
        }
    }

    private var title: String {
        switch outcome {
        case .success: "Check-in feito!"
        case .alreadyToday: "Check-in já feito hoje"
        case .tooFar: "Você está longe"
        case .noLocation: "Precisamos da sua localização"
        case .invalidQR: "QR Code inválido"
        case .outdatedQR: "QR Code desatualizado"
        case .loyaltyQR: "Este QR é da fidelidade"
        case .rejected: "Check-in não aceito"
        case .notFound: "Local não encontrado"
        case .failed: "Não deu certo"
        }
    }

    private var message: String {
        switch outcome {
        case .success(let merchant, _): "Você fez check-in em \(merchant.name)."
        case .alreadyToday(let merchant): "Você já validou sua presença em \(merchant.name) hoje. Volte amanhã para ganhar mais XP!"
        case .tooFar(let merchant, let meters):
            "Você está a \(meters) m de \(merchant.name). Chegue a até \(Int(CheckInRules.maxDistanceMeters)) m do local para fazer o check-in."
        case .noLocation(let weak):
            weak ? "O sinal de GPS está fraco. Vá para um lugar aberto e tente de novo."
                 : "Permita a localização do +iTACARÉ em Ajustes e tente de novo. Usamos só para confirmar que você está no local."
        case .invalidQR: "Esse QR Code não é de um check-in do +iTACARÉ."
        case .outdatedQR: "Este QR é antigo. Peça ao local para mostrar o QR novo do balcão."
        case .loyaltyQR: "Abra Fidelidade, na tela inicial, e leia este QR por lá para ganhar o selo."
        case .rejected(let reason): reason
        case .notFound: "Não encontramos esse comércio. Peça para o estabelecimento conferir o QR Code."
        case .failed: "Não foi possível concluir agora. Tente de novo em instantes."
        }
    }
}
