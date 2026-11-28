import SwiftUI

/// Sub-aba Serviços: prestadores da cidade, pedido de orçamento por chat e avaliações.
struct ServicesView: View {
    @Environment(AppEnvironment.self) private var environment
    let model: ServicesViewModel

    @State private var editing: ServiceProvider?
    @State private var showForm = false
    @State private var reviewing: ServiceProvider?
    @State private var deleting: ServiceProvider?
    @State private var reportTarget: ReportTarget?
    @State private var blockCandidate: BlockCandidate?
    @State private var route: ChatRoute?
    @State private var contactingID: String?

    private var userID: String? { environment.session.userID?.uuidString.lowercased() }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                SectionTitleBar(title: "Serviços", subtitle: "Prestadores de Itacaré", actionTitle: "Anunciar") {
                    editing = nil
                    showForm = true
                }
                ListStateView(state: model.state, isEmpty: model.providers.isEmpty, emptyTitle: "Nenhum serviço ainda",
                              emptyText: "Seja o primeiro a anunciar o seu serviço.", symbol: "wrench.and.screwdriver",
                              retry: { Task { await model.load(userID: userID) } }) {
                    LazyVStack(spacing: 14) {
                        ForEach(model.providers) { provider in card(provider) }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .navigationDestination(item: $route) { route in
            if let userID { ThreadChatView(model: environment.community.chat(for: route, userID: userID)) }
        }
        .task { await model.load(userID: userID) }
        .refreshable { await model.load(userID: userID) }
        .sheet(isPresented: $showForm) {
            if let userID { ServiceFormSheet(model: model, editing: editing, userID: userID) }
        }
        .sheet(item: $reviewing) { provider in
            if let userID {
                ReviewSheet(provider: provider, model: model, userID: userID, userName: environment.profile.displayName)
            }
        }
        .confirmationDialog("Excluir este serviço?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible) {
            Button("Excluir", role: .destructive) {
                if let provider = deleting, let userID { Task { await model.delete(provider, userID: userID) } }
                deleting = nil
            }
            Button("Cancelar", role: .cancel) { deleting = nil }
        } message: {
            Text("O anúncio será removido permanentemente.")
        }
        .moderationDialogs(report: $reportTarget, block: $blockCandidate, moderation: model.moderation, userID: userID)
        .noticeAlert(Binding(get: { model.notice }, set: { model.notice = $0 }))
    }

    private func card(_ provider: ServiceProvider) -> some View {
        let own = provider.userID == userID
        return VStack(alignment: .leading, spacing: 10) {
            CoverImage(urlString: provider.photoURLs.first, symbol: "wrench.and.screwdriver.fill", height: 140)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(provider.name).font(.play(.headline, bold: true))
                    HStack(spacing: 8) {
                        Label(provider.ratingText, systemImage: "star.fill").font(.play(.caption, bold: true)).foregroundStyle(Color.partnerGold)
                        if let price = provider.priceRange, !price.isEmpty {
                            Text(price).font(.play(.caption, bold: true)).foregroundStyle(Color.brand)
                        }
                    }
                }
                Spacer()
                ListingMenu(isOwner: own, onEdit: { editing = provider; showForm = true }, onDelete: { deleting = provider },
                            onReport: { reportTarget = .listing(.service, id: provider.id, ownerID: provider.userID) },
                            onBlock: { blockCandidate = BlockCandidate(id: provider.userID, name: provider.name) })
            }
            Text(provider.description).font(.play(.subheadline)).foregroundStyle(.secondary).lineLimit(4)
            if let pix = provider.pixKey, !pix.isEmpty {
                Label("Pix: \(pix)", systemImage: "qrcode").font(.play(.caption)).foregroundStyle(.secondary).textSelection(.enabled)
            }
            HStack(spacing: 10) {
                Button {
                    guard let userID else { return }
                    contactingID = provider.id
                    Task {
                        route = await model.startChat(with: provider, userID: userID)
                        contactingID = nil
                    }
                } label: {
                    Group {
                        if contactingID == provider.id { ProgressView() } else { Text(own ? "Ver mensagens" : "Pedir orçamento") }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.brandPrimary)
                .disabled(contactingID != nil)
                if !own {
                    Button { reviewing = provider } label: { Label("Avaliar", systemImage: "star").frame(maxWidth: .infinity) }
                        .buttonStyle(.brandTinted)
                }
            }
        }
        .cardStyle()
    }
}

struct ServiceFormSheet: View {
    @Environment(\.dismiss) private var dismiss
    let model: ServicesViewModel
    let editing: ServiceProvider?
    let userID: String

    @State private var draft = ServiceDraft()
    @State private var existing: [String] = []
    @State private var newPhotos: [Data] = []

    var body: some View {
        NavigationStack {
            Form {
                Section("O serviço") {
                    TextField("Nome (ex.: Aulas de surf com João)", text: $draft.name)
                    TextField("Descrição", text: $draft.description, axis: .vertical).lineLimit(3...8)
                    TextField("Faixa de preço (ex.: R$ 100 a R$ 200)", text: $draft.priceRange)
                    TextField("Chave Pix (opcional)", text: $draft.pixKey).textInputAutocapitalization(.never).autocorrectionDisabled()
                }
                Section("Fotos") { PhotoField(existing: $existing, newPhotos: $newPhotos) }
                Section {
                    Button {
                        Task { if await model.save(draft, newPhotos: newPhotos, keeping: existing, editing: editing, userID: userID) { dismiss() } }
                    } label: {
                        Group { if model.isSaving { ProgressView() } else { Text(editing == nil ? "Publicar serviço" : "Salvar alterações") } }
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(!draft.isValid || model.isSaving)
                }
            }
            .navigationTitle(editing == nil ? "Novo serviço" : "Editar serviço")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } } }
            .onAppear {
                if let editing {
                    draft = ServiceDraft(name: editing.name, description: editing.description, priceRange: editing.priceRange ?? "", pixKey: editing.pixKey ?? "")
                    existing = editing.photoURLs
                }
            }
        }
    }
}

struct ReviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    let provider: ServiceProvider
    let model: ServicesViewModel
    let userID: String
    let userName: String

    @State private var rating = 5
    @State private var comment = ""
    @State private var isSending = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Sua nota para \(provider.name)") {
                    HStack(spacing: 10) {
                        ForEach(1...5, id: \.self) { value in
                            Image(systemName: value <= rating ? "star.fill" : "star")
                                .font(.title).foregroundStyle(Color.partnerGold)
                                .onTapGesture { rating = value }
                                .accessibilityLabel("\(value) estrela\(value == 1 ? "" : "s")")
                                .accessibilityAddTraits(.isButton)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                Section("Comentário (opcional)") { TextField("Como foi?", text: $comment, axis: .vertical).lineLimit(3...6) }
                Section {
                    Button {
                        isSending = true
                        Task {
                            if await model.review(provider, rating: rating, comment: comment, userID: userID, userName: userName) { dismiss() }
                            isSending = false
                        }
                    } label: {
                        Group { if isSending { ProgressView() } else { Text("Enviar avaliação") } }.frame(maxWidth: .infinity)
                    }
                    .disabled(isSending)
                }
            }
            .navigationTitle("Avaliar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } } }
        }
    }
}
