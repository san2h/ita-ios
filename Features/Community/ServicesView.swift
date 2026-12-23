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
                Picker("Mostrar", selection: Binding(get: { model.filter }, set: { model.filter = $0 })) {
                    ForEach(ServicesViewModel.Filter.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                ListStateView(state: model.state, isEmpty: model.providers.isEmpty, emptyTitle: model.filter == .jobs ? "Nenhuma vaga divulgada" : "Nenhum serviço ainda",
                              emptyText: model.filter == .jobs ? "As vagas dos comércios de Itacaré aparecem aqui." : "Seja o primeiro a anunciar o seu serviço.", symbol: "wrench.and.screwdriver",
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
            if let userID { ServiceFormSheet(model: model, editing: editing, userID: userID, canPostJobs: JobType.canPost(userType: environment.session.userType)) }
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
                        if provider.isJob {
                            Label("Vaga" + (provider.jobType.map { " · \($0.title)" } ?? ""), systemImage: "briefcase.fill")
                                .font(.play(.caption, bold: true)).foregroundStyle(Color.brandSecondary)
                        } else {
                            Label(provider.ratingText, systemImage: "star.fill").font(.play(.caption, bold: true)).foregroundStyle(Color.partnerGold)
                        }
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
                        if contactingID == provider.id { ProgressView() } else { Text(own ? "Ver mensagens" : (provider.isJob ? "Tenho interesse" : "Pedir orçamento")) }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.brandPrimary)
                .disabled(contactingID != nil)
                if !own && !provider.isJob {
                    Button {
                        if model.canReview(provider) { reviewing = provider } else { model.notice = ServicesViewModel.reviewLockedText }
                    } label: { Label(model.myReviews[provider.id] == nil ? "Avaliar" : "Sua nota", systemImage: model.myReviews[provider.id] == nil ? "star" : "star.fill").frame(maxWidth: .infinity) }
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
    var canPostJobs = false

    @State private var draft = ServiceDraft()
    @State private var existing: [String] = []
    @State private var newPhotos: [Data] = []

    var body: some View {
        NavigationStack {
            Form {
                if canPostJobs && editing == nil {
                    Section {
                        Picker("Tipo", selection: $draft.isJob) { Text("Serviço").tag(false); Text("Vaga").tag(true) }.pickerStyle(.segmented)
                    }
                }
                Section(draft.isJob ? "A vaga" : "O serviço") {
                    TextField(draft.isJob ? "Título (ex.: Garçom, Recepcionista)" : "Nome (ex.: Aulas de surf com João)", text: $draft.name)
                    TextField("Descrição", text: $draft.description, axis: .vertical).lineLimit(3...8)
                    TextField(draft.isJob ? "Salário ou faixa (opcional)" : "Faixa de preço (ex.: R$ 100 a R$ 200)", text: $draft.priceRange)
                    if draft.isJob {
                        Picker("Contrato", selection: $draft.jobType) {
                            Text("Não informar").tag(JobType?.none)
                            ForEach(JobType.allCases) { Text($0.title).tag(JobType?.some($0)) }
                        }
                    } else {
                        TextField("Chave Pix (opcional)", text: $draft.pixKey).textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                }
                Section("Fotos") { PhotoField(existing: $existing, newPhotos: $newPhotos) }
                Section {
                    Button {
                        Task { if await model.save(draft, newPhotos: newPhotos, keeping: existing, editing: editing, userID: userID) { dismiss() } }
                    } label: {
                        Group { if model.isSaving { ProgressView() } else { Text(editing != nil ? "Salvar alterações" : (draft.isJob ? "Publicar vaga" : "Publicar serviço")) } }
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(!draft.isValid || model.isSaving)
                }
            }
            .navigationTitle("\(editing == nil ? (draft.isJob ? "Nova" : "Novo") : "Editar") \(draft.isJob ? "vaga" : "serviço")")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } } }
            .onAppear {
                if let editing {
                    draft = ServiceDraft(isJob: editing.isJob, jobType: editing.jobType, name: editing.name, description: editing.description, priceRange: editing.priceRange ?? "", pixKey: editing.pixKey ?? "")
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
            .onAppear {
                if let mine = model.myReviews[provider.id] { rating = min(5, max(1, mine.rating)); comment = mine.comment }
            }
            .navigationTitle(model.myReviews[provider.id] == nil ? "Avaliar" : "Editar avaliação")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } } }
        }
    }
}
