import AVFoundation
import Foundation
import Observation

/// Voz do Guia: pede o áudio à função `gemini-tts` (voz Kore, igual ao web) e toca com `AVAudioPlayer`.
@MainActor
@Observable
final class GuideSpeechOutput: NSObject, AVAudioPlayerDelegate {
    enum State: Equatable {
        case idle
        case loading(messageID: UUID)
        case speaking(messageID: UUID)
    }

    private(set) var state: State = .idle
    private(set) var failed = false

    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private let endpoint = AppConfig.supabaseURL.appendingPathComponent("functions/v1/gemini-tts")

    func isActive(_ id: UUID) -> Bool {
        switch state {
        case let .loading(current), let .speaking(current): current == id
        case .idle: false
        }
    }

    /// Toque no alto-falante: fala a mensagem ou, se já está falando, para.
    func toggle(text: String, messageID: UUID) {
        if isActive(messageID) {
            stop()
            return
        }
        stop()
        let clean = SpeechTextCleaner.clean(text)
        guard !clean.isEmpty else { return }
        failed = false
        state = .loading(messageID: messageID)
        task = Task { [weak self] in
            guard let self else { return }
            do {
                let audio = try await self.fetchAudio(for: clean)
                try Task.checkCancellation()
                try self.play(audio, messageID: messageID)
            } catch is CancellationError {
                // parou antes de começar
            } catch {
                self.failed = true
                self.state = .idle
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        player?.stop()
        player = nil
        state = .idle
    }

    private func fetchAudio(for text: String) async throws -> Data {
        var request = URLRequest(url: endpoint, timeoutInterval: 40)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(AppConfig.supabaseAnonKey)", forHTTPHeaderField: "Authorization")
        request.setValue(AppConfig.supabaseAnonKey, forHTTPHeaderField: "apikey")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["text": text, "voice": "Kore"])
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200, !data.isEmpty else {
            throw GuideLLMError.emptyResponse
        }
        return data
    }

    private func play(_ data: Data, messageID: UUID) throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .spokenAudio)
        try session.setActive(true)
        let player = try AVAudioPlayer(data: Self.playableData(from: data))
        player.delegate = self
        self.player = player
        player.play()
        state = .speaking(messageID: messageID)
    }

    /// A função devolve o áudio do Gemini, que pode vir como PCM cru (16 bits, 24 kHz, mono) mesmo
    /// rotulado como mp3. Se não houver cabeçalho reconhecível, embrulha em WAV para o `AVAudioPlayer` tocar.
    nonisolated static func playableData(from data: Data) -> Data {
        guard data.count > 12 else { return data }
        let head = [UInt8](data.prefix(4))
        let isRIFF = head == Array("RIFF".utf8)
        let isID3 = Array(head.prefix(3)) == Array("ID3".utf8)
        let isMPEGFrame = head[0] == 0xFF && (head[1] & 0xE0) == 0xE0
        let isMP4 = [UInt8](data[4..<8]) == Array("ftyp".utf8)
        let isOgg = head == Array("OggS".utf8)
        if isRIFF || isID3 || isMPEGFrame || isMP4 || isOgg { return data }
        return wavWrapping(pcm: data, sampleRate: 24_000, channels: 1, bitsPerSample: 16)
    }

    nonisolated static func wavWrapping(pcm: Data, sampleRate: Int, channels: Int, bitsPerSample: Int) -> Data {
        func le32(_ value: Int) -> [UInt8] { (0..<4).map { UInt8((value >> ($0 * 8)) & 0xFF) } }
        func le16(_ value: Int) -> [UInt8] { (0..<2).map { UInt8((value >> ($0 * 8)) & 0xFF) } }
        let byteRate = sampleRate * channels * bitsPerSample / 8
        var header = Data()
        header.append(contentsOf: Array("RIFF".utf8)); header.append(contentsOf: le32(36 + pcm.count))
        header.append(contentsOf: Array("WAVE".utf8)); header.append(contentsOf: Array("fmt ".utf8))
        header.append(contentsOf: le32(16)); header.append(contentsOf: le16(1)); header.append(contentsOf: le16(channels))
        header.append(contentsOf: le32(sampleRate)); header.append(contentsOf: le32(byteRate))
        header.append(contentsOf: le16(channels * bitsPerSample / 8)); header.append(contentsOf: le16(bitsPerSample))
        header.append(contentsOf: Array("data".utf8)); header.append(contentsOf: le32(pcm.count))
        return header + pcm
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.state = .idle
            self.player = nil
        }
    }
}
