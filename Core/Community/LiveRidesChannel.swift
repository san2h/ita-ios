import Foundation
import Supabase

/// Canal de posições ao vivo (Realtime Presence). Atrás de protocolo para testes e prints.
@MainActor
protocol LiveRidesChannel: AnyObject {
    /// Entra no canal e devolve a lista atual de participantes a cada mudança (inclui o próprio usuário).
    func join(userID: String) async -> AsyncStream<[LiveParticipant]>
    func publish(_ me: LiveParticipant) async
    /// Para de aparecer para os outros, sem sair do canal.
    func stopPublishing() async
    func leave() async
}

/// Mesmo canal do web (`rides_live_channel`, chave de presença = id do usuário).
@MainActor
final class SupabaseLiveRidesChannel: LiveRidesChannel {
    private let client: SupabaseClient
    private var channel: RealtimeChannelV2?
    private var listener: Task<Void, Never>?

    init(client: SupabaseClient) { self.client = client }

    func join(userID: String) async -> AsyncStream<[LiveParticipant]> {
        await leave()
        let channel = client.channel("rides_live_channel") { $0.presence.key = userID }
        self.channel = channel
        let (stream, continuation) = AsyncStream<[LiveParticipant]>.makeStream()
        // Registrar o ouvinte ANTES de assinar para não perder o estado inicial.
        let changes = channel.presenceChange()
        listener = Task {
            var people: [String: LiveParticipant] = [:]
            for await action in changes {
                // Uma atualização chega como saída (estado antigo) + entrada (novo): saídas primeiro.
                for key in action.leaves.keys { people[key] = nil }
                for (key, presence) in action.joins {
                    if let state = try? presence.decodeState(as: LiveParticipant.self) { people[key] = state }
                }
                continuation.yield(Array(people.values))
            }
            continuation.finish()
        }
        await channel.subscribe()
        return stream
    }

    func publish(_ me: LiveParticipant) async {
        try? await channel?.track(me)
    }

    func stopPublishing() async {
        await channel?.untrack()
    }

    func leave() async {
        listener?.cancel()
        listener = nil
        guard let channel else { return }
        await channel.untrack()
        await client.removeChannel(channel)
        self.channel = nil
    }
}
