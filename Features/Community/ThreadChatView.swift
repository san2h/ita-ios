import PhotosUI
import SwiftUI

/// Chat de um anúncio (Serviços, Caronas, Mercado ou BnB).
struct ThreadChatView: View {
    @State private var model: ThreadChatViewModel
    @State private var reportTarget: ReportTarget?
    @State private var blockCandidate: BlockCandidate?
    @State private var photoItem: PhotosPickerItem?

    init(model: ThreadChatViewModel) { _model = State(initialValue: model) }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 8) {
                        if model.messages.isEmpty {
                            Text(model.isOwner ? "Ninguém escreveu ainda." : "Mande a primeira mensagem.")
                                .font(.play(.footnote)).foregroundStyle(.secondary).padding(.top, 40)
                        }
                        ForEach(model.messages) { message in bubble(message).id(message.id) }
                    }
                    .padding(16)
                }
                .onChange(of: model.messages.last?.id) { _, id in
                    if let id { withAnimation { proxy.scrollTo(id, anchor: .bottom) } }
                }
                .onAppear { if let id = model.messages.last?.id { proxy.scrollTo(id, anchor: .bottom) } }
            }
            completionBar
            composer
        }
        .navigationTitle(model.route.title)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await model.load()
            // Chat "ao vivo" simples: recarrega a cada 5 s enquanto a tela está aberta.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                if Task.isCancelled { break }
                await model.reload()
            }
        }
        .moderationDialogs(report: $reportTarget, block: $blockCandidate, moderation: model.moderation, userID: model.userID)
        .noticeAlert($model.notice)
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let jpeg = AvatarImage.jpeg(from: data) {
                    await model.sendImage(jpeg: jpeg)
                }
                photoItem = nil
            }
        }
    }

    @ViewBuilder private var completionBar: some View {
        let state = model.completionState
        if state != .hidden {
            HStack(spacing: 10) {
                Text(completionText(state)).font(.play(.footnote)).foregroundStyle(.secondary)
                Spacer(minLength: 0)
                if state != .waitingOther {
                    Button { Task { await model.markDone() } } label: {
                        Text(state == .needsMyConfirmation ? "Confirmar" : (state == .done ? "Novo serviço feito" : "Serviço realizado"))
                            .font(.play(.footnote, bold: true))
                    }
                    .buttonStyle(.bordered)
                    .disabled(model.isMarking)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Color(.secondarySystemBackground))
        }
    }

    private func completionText(_ state: ThreadChatViewModel.CompletionState) -> String {
        switch state {
        case .hidden: ""
        case .canMark: "O serviço foi feito? Os dois confirmam para liberar a avaliação."
        case .waitingOther: "Aguardando \(model.isOwner ? "o cliente" : "o prestador") confirmar o serviço."
        case .needsMyConfirmation: "\(model.isOwner ? "O cliente" : "O prestador") marcou o serviço como realizado."
        case .done: model.isOwner ? "Serviço confirmado pelos dois." : "Serviço confirmado. Você já pode avaliar em Serviços."
        }
    }

    private var composer: some View {
        HStack(spacing: 8) {
            if model.supportsImages {
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Image(systemName: model.isUploading ? "hourglass" : "photo").frame(width: 40, height: 44).foregroundStyle(Color.brandSecondary)
                }
                .disabled(model.isUploading)
                .accessibilityLabel("Enviar foto")
            }
            TextField("Mensagem…", text: $model.draft, axis: .vertical)
                .lineLimit(1...4)
                .padding(.horizontal, 12).padding(.vertical, 10)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            Button { Task { await model.send() } } label: {
                Image(systemName: "paperplane.fill").frame(width: 44, height: 44)
                    .background(model.canSend ? Color.brand : Color.gray.opacity(0.4), in: Circle())
                    .foregroundStyle(.white)
            }
            .disabled(!model.canSend)
            .accessibilityLabel("Enviar mensagem")
        }
        .padding(12)
        .background(.bar)
    }

    private func bubble(_ message: ThreadMessage) -> some View {
        let own = model.isOwn(message.senderID)
        return VStack(alignment: own ? .trailing : .leading, spacing: 2) {
            if !own { Text(message.authorName ?? "Usuário").font(.system(size: 10)).foregroundStyle(.secondary).padding(.leading, 4) }
            VStack(alignment: .leading, spacing: 6) {
                if let url = message.imageURL {
                    RemoteImage(urlString: url) { Color(.tertiarySystemFill) }
                        .frame(width: 200, height: 200)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                } else {
                    Text(message.content).font(.play(.body))
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 9)
            .foregroundStyle(own ? Color.white : Color.primary)
            .background(own ? Color.brandSecondary : Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contextMenu {
                if !own {
                    Button { reportTarget = .threadMessage(model.route.kind, id: message.id, authorID: message.senderID) } label: {
                        Label("Denunciar mensagem", systemImage: "exclamationmark.bubble")
                    }
                    Button(role: .destructive) { blockCandidate = BlockCandidate(id: message.senderID, name: message.authorName ?? "usuário") } label: {
                        Label("Bloquear usuário", systemImage: "hand.raised")
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: own ? .trailing : .leading)
    }
}
