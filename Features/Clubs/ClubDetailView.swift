import PhotosUI
import SwiftUI

/// Dentro do clube: Info (entrar), Chat, Membros e Galeria. Denunciar e bloquear em cada mensagem, foto e membro.
struct ClubDetailView: View {
    @State private var model: ClubDetailViewModel
    @State private var reportTarget: ReportTarget?
    @State private var blockCandidate: (id: String, name: String)?
    @State private var photoItem: PhotosPickerItem?

    init(model: ClubDetailViewModel, initialTab: ClubDetailViewModel.Tab = .info) {
        if initialTab != .info { model.tab = initialTab }
        _model = State(initialValue: model)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if model.availableTabs.count > 1 {
                Picker("Seção", selection: $model.tab) {
                    ForEach(model.availableTabs) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            Group {
                switch model.tab {
                case .info: info
                case .chat: chat
                case .members: members
                case .gallery: gallery
                }
            }
        }
        .navigationTitle(model.club.name)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: model.tab) { await model.refresh() }
        .task(id: model.tab) {
            // Chat "ao vivo" simples: recarrega a cada 5 s enquanto a aba está aberta.
            guard model.tab == .chat else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                if Task.isCancelled { break }
                await model.loadMessages()
            }
        }
        .confirmationDialog("Denunciar", isPresented: Binding(get: { reportTarget != nil }, set: { if !$0 { reportTarget = nil } }),
                            titleVisibility: .visible) {
            ForEach(ReportReason.allCases) { reason in
                Button(reason.rawValue) {
                    if let target = reportTarget { Task { await model.report(target, reason: reason) } }
                    reportTarget = nil
                }
            }
            Button("Cancelar", role: .cancel) { reportTarget = nil }
        } message: {
            Text("Por que você está denunciando? Nossa equipe vai analisar.")
        }
        .alert("Bloquear \(blockCandidate?.name ?? "usuário")?",
               isPresented: Binding(get: { blockCandidate != nil }, set: { if !$0 { blockCandidate = nil } })) {
            Button("Bloquear", role: .destructive) {
                if let candidate = blockCandidate { Task { await model.block(candidate.id) } }
                blockCandidate = nil
            }
            Button("Cancelar", role: .cancel) { blockCandidate = nil }
        } message: {
            Text("Você não verá mais as mensagens e fotos dessa pessoa nos clubes.")
        }
        .alert("+iTA", isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.notice ?? "")
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let jpeg = AvatarImage.jpeg(from: data) {
                    await model.upload(jpeg: jpeg)
                }
                photoItem = nil
            }
        }
    }

    // MARK: Cabeçalho e info

    private var header: some View {
        RemoteImage(urlString: model.club.imageURL) {
            LinearGradient(colors: [Color(hex: 0x123A5C), Color(hex: 0x0B1B2E)], startPoint: .topLeading, endPoint: .bottomTrailing)
                .overlay(Image(systemName: "person.3.fill").font(.system(size: 44)).foregroundStyle(.white.opacity(0.25)))
        }
        .frame(height: 120)
        .frame(maxWidth: .infinity)
        .clipped()
        .overlay(alignment: .bottomLeading) {
            Text(model.club.category).font(.system(size: 11, weight: .bold))
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(12)
        }
    }

    private var info: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(model.club.name).font(.play(.title2, bold: true))
                Text(model.club.description ?? "Comunidade exclusiva do +iTACARÉ.")
                    .font(.play(.body)).foregroundStyle(.secondary)
                HStack(spacing: 12) {
                    infoTile("Assinatura", model.club.priceText, tint: model.club.isPaid ? .partnerGold : .green)
                    infoTile("Vagas", model.club.limitText, tint: .brandSecondary)
                }
                if model.isMember {
                    Label("Você é membro deste clube", systemImage: "checkmark.circle.fill")
                        .font(.play(.subheadline, bold: true)).foregroundStyle(Color.brand)
                } else {
                    Button { Task { await model.join() } } label: {
                        Group {
                            if model.isJoining { ProgressView() } else {
                                Text(model.club.isPaid ? "Entrar por \(model.club.priceText)" : "Entrar no clube")
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.brandPrimary)
                    .disabled(model.isJoining)
                    if model.club.isPaid {
                        Text("Clubes pagos chegam em breve ao app.").font(.play(.footnote)).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(16)
        }
    }

    private func infoTile(_ title: String, _ value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title.uppercased()).font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary)
            Text(value).font(.play(.headline, bold: true)).foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: Chat

    private var chat: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 8) {
                        if model.messages.isEmpty {
                            Text("Mande a primeira mensagem no clube!").font(.play(.footnote)).foregroundStyle(.secondary).padding(.top, 40)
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
            HStack(spacing: 8) {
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
    }

    private func bubble(_ message: ClubMessage) -> some View {
        let own = model.isOwn(message.userID)
        return VStack(alignment: own ? .trailing : .leading, spacing: 2) {
            if !own { Text(message.authorName ?? "Membro").font(.system(size: 10)).foregroundStyle(.secondary).padding(.leading, 4) }
            Text(message.content)
                .font(.play(.body))
                .padding(.horizontal, 14).padding(.vertical, 9)
                .foregroundStyle(own ? Color.white : Color.primary)
                .background(own ? Color.brandSecondary : Color(.secondarySystemBackground),
                            in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .contextMenu {
                    if !own {
                        Button { reportTarget = .clubMessage(id: message.id, authorID: message.userID, clubID: model.club.id) } label: {
                            Label("Denunciar mensagem", systemImage: "exclamationmark.bubble")
                        }
                        Button(role: .destructive) { blockCandidate = (message.userID, message.authorName ?? "usuário") } label: {
                            Label("Bloquear usuário", systemImage: "hand.raised")
                        }
                    }
                }
        }
        .frame(maxWidth: .infinity, alignment: own ? .trailing : .leading)
    }

    // MARK: Membros

    private var members: some View {
        List {
            if model.members.isEmpty {
                Text("Nenhum membro encontrado.").foregroundStyle(.secondary)
            }
            ForEach(model.members) { member in
                HStack(spacing: 12) {
                    RemoteImage(urlString: member.avatarURL) {
                        Color.brandSecondary.opacity(0.2).overlay(Image(systemName: "person.fill").foregroundStyle(Color.brandSecondary))
                    }
                    .frame(width: 44, height: 44)
                    .clipShape(Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(member.name ?? "Membro").font(.play(.body, bold: true))
                        if let joined = member.joinedAt {
                            Text("Entrou em \(joined.formatted(.dateTime.day().month().year()))").font(.play(.caption)).foregroundStyle(.secondary)
                        }
                    }
                }
                .swipeActions {
                    if !model.isOwn(member.userID) {
                        Button(role: .destructive) { blockCandidate = (member.userID, member.name ?? "usuário") } label: {
                            Label("Bloquear", systemImage: "hand.raised")
                        }
                        Button { reportTarget = .user(id: member.userID) } label: {
                            Label("Denunciar", systemImage: "exclamationmark.bubble")
                        }
                        .tint(.orange)
                    }
                }
            }
        }
        .listStyle(.plain)
    }

    // MARK: Galeria

    private var gallery: some View {
        let uploading = model.isUploading
        return ScrollView {
            VStack(spacing: 12) {
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label(uploading ? "Enviando…" : "Adicionar foto", systemImage: "photo.badge.plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.brandPrimary)
                .disabled(model.isUploading)

                if model.photos.isEmpty {
                    Text("Nenhuma foto ainda. Seja o primeiro a compartilhar um momento!")
                        .font(.play(.footnote)).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.top, 24)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2), spacing: 8) {
                    ForEach(model.photos) { photo in
                        RemoteImage(urlString: photo.imageURL) { Color(.tertiarySystemFill) }
                            .aspectRatio(1, contentMode: .fill)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(alignment: .bottomLeading) {
                                Text(photo.authorName ?? "Membro").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                                    .padding(.horizontal, 8).padding(.vertical, 4)
                                    .background(.black.opacity(0.45), in: Capsule()).padding(6)
                            }
                            .contextMenu {
                                if !model.isOwn(photo.userID) {
                                    Button { reportTarget = .clubPhoto(id: photo.id, authorID: photo.userID, clubID: model.club.id) } label: {
                                        Label("Denunciar foto", systemImage: "exclamationmark.bubble")
                                    }
                                    Button(role: .destructive) { blockCandidate = (photo.userID, photo.authorName ?? "usuário") } label: {
                                        Label("Bloquear usuário", systemImage: "hand.raised")
                                    }
                                }
                            }
                    }
                }
            }
            .padding(16)
        }
    }
}
