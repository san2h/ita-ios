import SwiftUI

/// Entrada da aba Guia IA: pede o consentimento de IA na primeira vez e depois mostra o chat.
struct GuideScreen: View {
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        if environment.aiConsent.isGranted {
            GuideView(model: environment.guideChat)
        } else {
            AIConsentView().onAppear { environment.pendingGuideVoice = false }
        }
    }
}

struct GuideView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.openURL) private var openURL
    @Bindable var model: GuideChatViewModel
    @State private var voiceInput = GuideSpeechInput()
    @FocusState private var isFieldFocused: Bool

    private var speech: GuideSpeechOutput { environment.guideSpeech }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(model.messages) { message in
                        MessageRow(
                            message: message,
                            isSpeaking: speech.isActive(message.id),
                            isLoadingAudio: isLoadingAudio(message.id),
                            onSpeak: { speech.toggle(text: message.text, messageID: message.id) },
                            onAction: perform,
                            onRetry: model.retry
                        )
                        .id(message.id)
                    }
                    if model.showsSuggestions { suggestions }
                    if model.isLoading { TypingIndicator().id("typing") }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: model.messages.count) { scrollToEnd(proxy) }
            .onChange(of: model.isLoading) { scrollToEnd(proxy) }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { inputBar }
        .nightBackground()
        .navigationTitle("Guia IA")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    speech.stop()
                    model.reset()
                } label: {
                    Label("Nova conversa", systemImage: "square.and.pencil")
                }
                .disabled(model.messages.count <= 1 && !model.isLoading)
            }
        }
        .onAppear {
            voiceInput.onEnd = { text in model.send(text) }
            startPendingVoice()
        }
        .onChange(of: environment.pendingGuideVoice) { startPendingVoice() }
        .onDisappear {
            speech.stop()
            if voiceInput.isListening { voiceInput.stop() }
        }
        .onChange(of: voiceInput.transcript) { _, text in
            if voiceInput.isListening { model.input = text }
        }
    }

    // MARK: Peças

    private var suggestions: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(GuideSystemPrompt.suggestions, id: \.self) { suggestion in
                Button { model.send(suggestion) } label: {
                    Text(suggestion)
                        .font(.play(.callout))
                        .multilineTextAlignment(.leading)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.brand.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .foregroundStyle(Color.brand)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var inputBar: some View {
        VStack(spacing: 6) {
            if let failure = voiceInput.failure {
                Text(failure == .permissionDenied
                     ? "Permita o microfone e o reconhecimento de voz em Ajustes para falar com o Guia."
                     : "O reconhecimento de voz não está disponível agora.")
                    .font(.play(.caption))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
            }
            if speech.failed {
                Text("Não consegui gerar o áudio agora. Tente novamente.")
                    .font(.play(.caption))
                    .foregroundStyle(.secondary)
            }
            HStack(alignment: .bottom, spacing: 8) {
                TextField(voiceInput.isListening ? "Ouvindo…" : "Pergunte ao Guia IA", text: $model.input, axis: .vertical)
                    .font(.play(.body))
                    .lineLimit(1...4)
                    .focused($isFieldFocused)
                    .submitLabel(.send)
                    .onSubmit { model.send() }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 20, style: .continuous))

                Button {
                    isFieldFocused = false
                    speech.stop()
                    voiceInput.toggle()
                } label: {
                    Image(systemName: voiceInput.isListening ? "stop.fill" : "mic.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .frame(width: 44, height: 44)
                        .foregroundStyle(voiceInput.isListening ? .white : Color.brand)
                        .background(voiceInput.isListening ? Color.red : Color.brand.opacity(0.14), in: Circle())
                }
                .accessibilityLabel(voiceInput.isListening ? "Parar de ouvir" : "Falar com o Guia IA")

                Button {
                    model.send()
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 18, weight: .bold))
                        .frame(width: 44, height: 44)
                        .foregroundStyle(.white)
                        .background(Color.brand, in: Circle())
                        .opacity(model.canSend ? 1 : 0.4)
                }
                .disabled(!model.canSend)
                .accessibilityLabel("Enviar")
            }
            .padding(.horizontal, 12)
        }
        .padding(.vertical, 8)
        .background(Color.surface)
    }

    /// Microfone da Home: a conversa já abre ouvindo.
    private func startPendingVoice() {
        guard environment.pendingGuideVoice else { return }
        environment.pendingGuideVoice = false
        speech.stop()
        if !voiceInput.isListening { voiceInput.toggle() }
    }

    private func isLoadingAudio(_ id: UUID) -> Bool {
        if case let .loading(current) = speech.state { return current == id }
        return false
    }

    private func scrollToEnd(_ proxy: ScrollViewProxy) {
        withAnimation(.easeOut(duration: 0.2)) {
            if model.isLoading {
                proxy.scrollTo("typing", anchor: .bottom)
            } else if let last = model.messages.last {
                proxy.scrollTo(last.id, anchor: .bottom)
            }
        }
    }

    private func perform(_ action: GuideAction) {
        switch GuideActionRouter.outcome(for: action) {
        case let .showTab(tab, category):
            environment.pendingMapCategory = category
            environment.selectedTab = tab
        case let .openWeb(url):
            openURL(url)
        case .ignored:
            break
        }
    }
}

// MARK: - Mensagem

private struct MessageRow: View {
    let message: GuideMessage
    let isSpeaking: Bool
    let isLoadingAudio: Bool
    let onSpeak: () -> Void
    let onAction: (GuideAction) -> Void
    let onRetry: () -> Void

    var body: some View {
        switch message.role {
        case .user:
            Text(message.text)
                .font(.play(.body))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.brand, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.leading, 48)
        case .assistant:
            assistant
        }
    }

    private var assistant: some View {
        let parts = ActionParser.parse(message.text)
        let actions: [GuideAction] = parts.compactMap {
            if case let .action(action) = $0 { return action }
            return nil
        }
        let body = ActionParser.plainText(message.text).trimmingCharacters(in: .whitespacesAndNewlines)

        return VStack(alignment: .leading, spacing: 8) {
            if !body.isEmpty {
                Text(Self.markdown(body))
                    .font(.play(.body))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            ForEach(Array(actions.enumerated()), id: \.offset) { _, action in
                Button { onAction(action) } label: {
                    Label(action.label, systemImage: Self.symbol(for: action))
                        .font(.play(.callout, bold: true))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color.brand.opacity(0.14), in: Capsule())
                        .foregroundStyle(Color.brand)
                }
                .buttonStyle(.plain)
            }
            if message.isError {
                Button("Tentar de novo", action: onRetry)
                    .font(.play(.callout, bold: true))
                    .foregroundStyle(Color.brand)
            } else if !message.isWelcome {
                Button(action: onSpeak) {
                    if isLoadingAudio {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: isSpeaking ? "stop.circle.fill" : "speaker.wave.2.fill")
                    }
                }
                .foregroundStyle(.secondary)
                .accessibilityLabel(isSpeaking ? "Parar áudio" : "Ouvir resposta")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.trailing, 32)
    }

    private static func symbol(for action: GuideAction) -> String {
        switch action {
        case .map: "map.fill"
        case .preview: "eye.fill"
        case .nav: "arrow.right.circle.fill"
        }
    }

    static func markdown(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }
}

private struct TypingIndicator: View {
    @State private var phase = false

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .frame(width: 8, height: 8)
                    .scaleEffect(phase ? 1 : 0.6)
                    .opacity(phase ? 1 : 0.4)
                    .animation(.easeInOut(duration: 0.6).repeatForever().delay(Double(index) * 0.15), value: phase)
            }
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .onAppear { phase = true }
        .accessibilityLabel("Guia IA está digitando")
    }
}
