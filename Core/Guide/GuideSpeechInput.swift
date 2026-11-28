import AVFoundation
import Foundation
import Observation
import Speech

/// Entrada de voz do Guia (reconhecimento pt-BR do iOS) com "watchdog" de silêncio, igual ao `useVoz.js`:
/// encerra sozinho após `silenceTimeout` sem fala nova, verificando a cada `pollInterval`.
///
/// REGRA INTOCÁVEL (CLAUDE.md #2): ao parar, primeiro atualiza a UI e entrega o texto (`onEnd`, que envia a
/// mensagem). Só depois, em segundo plano, encerra `AVAudioEngine` e `SFSpeechRecognitionTask`.
/// Nunca bloquear o envio esperando o hardware parar.
@MainActor
@Observable
final class GuideSpeechInput {
    enum Failure: Equatable {
        case permissionDenied
        case unavailable
    }

    static let silenceTimeout: TimeInterval = 2.0
    static let pollInterval: TimeInterval = 0.25
    /// Atraso antes de encerrar o hardware (mesmos 50 ms do `setTimeout` do web).
    static let hardwareStopDelay: TimeInterval = 0.05

    private(set) var isListening = false
    private(set) var transcript = ""
    private(set) var failure: Failure?

    /// Chamado ao terminar (silêncio ou toque no botão) com o texto reconhecido, já com a UI atualizada.
    @ObservationIgnored var onEnd: ((String) -> Void)?

    @ObservationIgnored private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "pt-BR"))
    @ObservationIgnored private var engine: AVAudioEngine?
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?
    @ObservationIgnored private var watchdog: Timer?
    @ObservationIgnored private var lastSpeechAt = Date()

    func toggle() {
        if isListening { stop() } else { Task { await start() } }
    }

    func start() async {
        guard !isListening else { return }
        failure = nil
        guard await Self.requestPermissions() else {
            failure = .permissionDenied
            return
        }
        guard let recognizer, recognizer.isAvailable else {
            failure = .unavailable
            return
        }
        do {
            try beginRecognition(with: recognizer)
        } catch {
            failure = .unavailable
            cleanUpHardware()
        }
    }

    /// Para pelo botão ou pelo silêncio. UI e envio primeiro; hardware depois.
    func stop() {
        guard isListening else { return }
        isListening = false
        watchdog?.invalidate()
        watchdog = nil
        let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        transcript = ""
        onEnd?(text)

        DispatchQueue.main.asyncAfter(deadline: .now() + Self.hardwareStopDelay) { [weak self] in
            self?.cleanUpHardware()
        }
    }

    // MARK: Interno

    private func beginRecognition(with recognizer: SFSpeechRecognizer) throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .measurement, options: .duckOthers)
        try session.setActive(true, options: .notifyOthersOnDeactivation)

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        self.request = request

        let engine = AVAudioEngine()
        self.engine = engine
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }
        engine.prepare()
        try engine.start()

        transcript = ""
        lastSpeechAt = Date()
        isListening = true

        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let finished = (result?.isFinal ?? false) || error != nil
            Task { @MainActor in
                guard let self, self.isListening else { return }
                if let text, !text.isEmpty, text != self.transcript {
                    self.transcript = text
                    self.lastSpeechAt = Date()
                }
                if finished { self.stop() }
            }
        }

        watchdog = Timer.scheduledTimer(withTimeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isListening else { return }
                if Date().timeIntervalSince(self.lastSpeechAt) >= Self.silenceTimeout { self.stop() }
            }
        }
    }

    private func cleanUpHardware() {
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        request?.endAudio()
        request = nil
        task?.cancel()
        task = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private static func requestPermissions() async -> Bool {
        let speech: Bool = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) }
        }
        guard speech else { return false }
        return await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { continuation.resume(returning: $0) }
        }
    }
}
