import SwiftUI

/// Consentimento para usar IA de terceiros (App Review Guidelines 5.1.2(i)): diz o que é enviado,
/// para quem, e só libera o Guia IA depois do aceite explícito.
struct AIConsentView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Image(systemName: "sparkles")
                    .font(.system(size: 44))
                    .foregroundStyle(Color.brand)
                    .accessibilityHidden(true)

                Text("Antes de conversar com o Guia IA")
                    .font(.play(.title2, bold: true))

                Text("O Guia IA usa inteligência artificial de terceiros para responder. Para isso, o +iTACARÉ envia a eles:")
                    .font(.play(.body))

                VStack(alignment: .leading, spacing: 12) {
                    bullet("text.bubble", "O que você escreve ou fala (a voz vira texto no seu iPhone) e as últimas mensagens da conversa.")
                    bullet("building.2", "Dados públicos do app relacionados à pergunta, como comércios, eventos e condições do mar.")
                    bullet("speaker.wave.2", "O texto da resposta, quando você toca no alto-falante para ouvi-la.")
                }

                Text("Quem recebe: provedores de IA contratados pelo +iTACARÉ (Google Gemini, Groq e NVIDIA), por meio dos nossos servidores. Seu e-mail, telefone e localização não são enviados. Evite incluir dados pessoais nas perguntas.")
                    .font(.play(.footnote))
                    .foregroundStyle(.secondary)

                Button("Entendi e aceito") { environment.aiConsent.grant() }
                    .buttonStyle(.brandPrimary)

                Button("Agora não") { environment.selectedTab = .home }
                    .font(.play(.body))
                    .frame(maxWidth: .infinity)

                Button("Política de privacidade") {
                    openURL(AppConfig.webBaseURL.appendingPathComponent("privacy"))
                }
                .font(.play(.footnote))
                .frame(maxWidth: .infinity)
            }
            .padding(24)
        }
        .nightBackground()
        .navigationTitle("Guia IA")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func bullet(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .foregroundStyle(Color.brand)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(text).font(.play(.callout))
        }
    }
}
