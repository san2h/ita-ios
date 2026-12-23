import SwiftUI

private extension View {
    func contentNotice(_ model: AdminContentViewModel) -> some View {
        alert("Aviso", isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.clearNotice() } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(model.notice ?? "") }
    }
}

/// Cartão com QR para imprimir/compartilhar (check-in do local ou presença do evento).
struct AdminQRCard: View {
    let title: String
    let payload: String

    var body: some View {
        VStack(spacing: 8) {
            QRCodeView(text: payload, size: 200, label: "QR Code de \(title)")
            Text(title).font(.play(.headline, bold: true)).multilineTextAlignment(.center)
            Text(payload).font(.play(.caption2)).lineLimit(2).foregroundStyle(.secondary).textSelection(.enabled).multilineTextAlignment(.center)
            ShareLink(item: payload) { Label("Compartilhar link", systemImage: "square.and.arrow.up") }.font(.play(.footnote))
        }
        .frame(maxWidth: .infinity)
    }
}

/// QR do local com código secreto (check-in ou fidelidade), igual ao "Mídia QR" do painel do Android.
struct AdminLocalQRSection: View {
    let repository: AdminContentRepository
    let place: AdminPlace
    @State private var kind = AdminQR.Kind.checkIn
    @State private var token: String?
    @State private var errorText: String?
    @State private var isLoading = false
    @State private var confirmRenew = false

    var body: some View {
        Section("QR do local") {
            Picker("Tipo", selection: $kind) { ForEach(AdminQR.Kind.allCases) { Text($0.rawValue).tag($0) } }
                .pickerStyle(.segmented)
                .task(id: kind) { await load(renew: false) }
            if let token {
                AdminQRCard(title: place.name, payload: AdminQR.url(kind, merchantID: place.id, token: token))
                Button("Gerar novo código", role: .destructive) { confirmRenew = true }
                    .disabled(isLoading)
                    .confirmationDialog("Gerar um código novo?", isPresented: $confirmRenew, titleVisibility: .visible) {
                        Button("Gerar novo", role: .destructive) { Task { await load(renew: true) } }
                    } message: { Text("O QR impresso deixa de funcionar e precisa ser trocado.") }
            } else if let errorText {
                Text(errorText).font(.play(.footnote)).foregroundStyle(.red)
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
    }

    private func load(renew: Bool) async {
        if !renew { token = nil }
        errorText = nil; isLoading = true
        defer { isLoading = false }
        do { token = try await repository.qrToken(kind, merchantID: place.id, renew: renew) }
        catch is CancellationError {}
        catch {
            token = nil
            errorText = ServerMessage.text(from: error) ?? "Não foi possível gerar o QR."
        }
    }
}

// MARK: Locais

struct AdminPlacesView: View {
    let model: AdminContentViewModel
    @State private var search = ""
    @State private var editing: Target?

    struct Target: Identifiable { let id = UUID(); let place: AdminPlace? }

    private var filtered: [AdminPlace] {
        let q = search.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? model.places : model.places.filter { $0.name.localizedCaseInsensitiveContains(q) || $0.category.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        List(filtered) { place in
            Button { editing = Target(place: place) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(place.name).font(.play(.body, bold: true))
                        if place.isPartner { Image(systemName: "star.fill").foregroundStyle(.yellow).accessibilityLabel("Parceiro") }
                    }
                    Text(place.category).font(.play(.caption)).foregroundStyle(.secondary)
                }
            }.buttonStyle(.plain)
        }
        .overlay { if model.places.isEmpty && !model.isLoading { ContentUnavailableView("Nenhum local", systemImage: "storefront") } }
        .searchable(text: $search, prompt: "Buscar local")
        .navigationTitle("Locais (\(model.places.count))")
        .toolbar { ToolbarItem(placement: .primaryAction) { Button { editing = Target(place: nil) } label: { Image(systemName: "plus") }.accessibilityLabel("Novo local") } }
        .task { await model.loadPlaces() }
        .refreshable { await model.loadPlaces() }
        .sheet(item: $editing) { PlaceFormSheet(model: model, place: $0.place) }
        .contentNotice(model)
    }
}

struct PlaceFormSheet: View {
    @Environment(\.dismiss) private var dismiss
    let model: AdminContentViewModel
    let place: AdminPlace?
    @State private var draft: PlaceDraft

    init(model: AdminContentViewModel, place: AdminPlace?) {
        self.model = model; self.place = place
        _draft = State(initialValue: place.map(PlaceDraft.init) ?? PlaceDraft())
    }

    private func linkField(_ title: String, _ text: Binding<String>) -> some View {
        TextField(title, text: text).textInputAutocapitalization(.never).keyboardType(.URL).autocorrectionDisabled()
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Local") {
                    TextField("Nome", text: $draft.name)
                    TextField("Categoria (ex.: restaurantes, praias)", text: $draft.category).textInputAutocapitalization(.never)
                    TextField("Descrição", text: $draft.description, axis: .vertical).lineLimit(2...5)
                    TextField("Endereço", text: $draft.address)
                    Toggle("Parceiro (pino em destaque)", isOn: $draft.isPartner)
                    Toggle("Faz delivery", isOn: $draft.hasDelivery)
                }
                Section("Posição no mapa") {
                    TextField("Latitude (ex.: -14.2784)", text: $draft.latitudeText).keyboardType(.numbersAndPunctuation)
                    TextField("Longitude (ex.: -38.9957)", text: $draft.longitudeText).keyboardType(.numbersAndPunctuation)
                }
                Section("Links") {
                    linkField("Imagem/logo", $draft.imageURL)
                    linkField("Reserva", $draft.reservationURL)
                    linkField("Cardápio", $draft.menuURL)
                    linkField("Loja", $draft.shopURL)
                    linkField("Serviço", $draft.serviceURL)
                }
                if let place {
                    AdminLocalQRSection(repository: model.repository, place: place)
                }
            }
            .navigationTitle(place == nil ? "Novo local" : "Editar local")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar") { Task { if await model.savePlace(draft, editingID: place?.id) { dismiss() } } }.disabled(model.isWorking)
                }
            }
            .contentNotice(model)
        }
    }
}

// MARK: Reivindicações

struct AdminClaimsView: View {
    let model: AdminContentViewModel

    var body: some View {
        List(model.claims) { claim in
            VStack(alignment: .leading, spacing: 6) {
                Text(claim.merchantName).font(.play(.body, bold: true))
                if let category = claim.category { Text(category).font(.play(.caption)).foregroundStyle(.secondary) }
                if let notes = claim.notes, !notes.isEmpty { Text(notes).font(.play(.footnote)) }
                if let date = claim.createdAt { Text(date.formatted(date: .abbreviated, time: .shortened)).font(.play(.caption2)).foregroundStyle(.secondary) }
                HStack {
                    Button("Aprovar") { Task { await model.decideClaim(claim, approve: true) } }.buttonStyle(.borderedProminent)
                    Button("Recusar", role: .destructive) { Task { await model.decideClaim(claim, approve: false) } }.buttonStyle(.bordered)
                }.disabled(model.isWorking)
            }
            .padding(.vertical, 4)
        }
        .overlay { if model.claims.isEmpty && !model.isLoading { ContentUnavailableView("Sem reivindicações pendentes", systemImage: "checkmark.seal") } }
        .navigationTitle("Reivindicações")
        .task { await model.loadClaims() }
        .refreshable { await model.loadClaims() }
        .contentNotice(model)
    }
}

// MARK: Promoções

struct AdminPromotionsView: View {
    let model: AdminContentViewModel
    @State private var editing: AdminPromotion?
    @State private var deleting: AdminPromotion?
    @State private var creating = false

    var body: some View {
        List(model.promotions) { promo in
            Button { editing = promo } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(promo.title).font(.play(.body, bold: true))
                    Text("\(AdminPromotion.statusTitle(promo.status)) · \(promo.clicks) cliques").font(.play(.caption)).foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)
            .swipeActions { Button("Excluir", role: .destructive) { deleting = promo } }
        }
        .overlay { if model.promotions.isEmpty && !model.isLoading { ContentUnavailableView("Nenhuma promoção", systemImage: "tag") } }
        .navigationTitle("Promoções")
        .toolbar { ToolbarItem(placement: .primaryAction) { Button { creating = true } label: { Image(systemName: "plus") }.accessibilityLabel("Novo aviso de promoção") } }
        .sheet(isPresented: $creating) { PromotionNoticeSheet(model: model) }
        .task { await model.loadPromotions() }
        .refreshable { await model.loadPromotions() }
        .sheet(item: $editing) { PromotionFormSheet(model: model, promotion: $0) }
        .confirmationDialog("Excluir esta promoção?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Excluir", role: .destructive) { if let p = deleting { Task { await model.deletePromotion(p) } } }
        }
        .contentNotice(model)
    }
}

struct PromotionFormSheet: View {
    @Environment(\.dismiss) private var dismiss
    let model: AdminContentViewModel
    @State private var promotion: AdminPromotion

    init(model: AdminContentViewModel, promotion: AdminPromotion) { self.model = model; _promotion = State(initialValue: promotion) }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Título", text: $promotion.title)
                TextField("Descrição", text: $promotion.description, axis: .vertical).lineLimit(3...6)
                Picker("Status", selection: $promotion.status) { ForEach(AdminPromotion.statuses, id: \.self) { Text(AdminPromotion.statusTitle($0)).tag($0) } }
                Text("Para criar um aviso novo, use o botão + da lista.").font(.play(.footnote)).foregroundStyle(.secondary)
            }
            .navigationTitle("Editar promoção")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar") { Task { if await model.updatePromotion(promotion) { dismiss() } } }.disabled(model.isWorking)
                }
            }
            .contentNotice(model)
        }
    }
}

// MARK: Clubes

struct AdminClubsView: View {
    let model: AdminContentViewModel
    @State private var editing: Target?
    @State private var deleting: Club?

    struct Target: Identifiable { let id = UUID(); let club: Club? }

    var body: some View {
        List(model.clubs) { club in
            Button { editing = Target(club: club) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(club.name).font(.play(.body, bold: true))
                    Text("\(club.category) · \(club.priceText) · \(club.limitText)").font(.play(.caption)).foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)
            .swipeActions { Button("Excluir", role: .destructive) { deleting = club } }
        }
        .overlay { if model.clubs.isEmpty && !model.isLoading { ContentUnavailableView("Nenhum clube", systemImage: "person.3") } }
        .navigationTitle("Clubes")
        .toolbar { ToolbarItem(placement: .primaryAction) { Button { editing = Target(club: nil) } label: { Image(systemName: "plus") }.accessibilityLabel("Novo clube") } }
        .task { await model.loadClubs() }
        .refreshable { await model.loadClubs() }
        .sheet(item: $editing) { ClubFormSheet(model: model, club: $0.club) }
        .confirmationDialog("Excluir este clube?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Excluir", role: .destructive) { if let c = deleting { Task { await model.deleteClub(c) } } }
        }
        .contentNotice(model)
    }
}

struct ClubFormSheet: View {
    @Environment(\.dismiss) private var dismiss
    let model: AdminContentViewModel
    let club: Club?
    @State private var draft: ClubDraft

    init(model: AdminContentViewModel, club: Club?) {
        self.model = model; self.club = club
        _draft = State(initialValue: club.map(ClubDraft.init) ?? ClubDraft())
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Nome", text: $draft.name)
                TextField("Descrição", text: $draft.description, axis: .vertical).lineLimit(3...6)
                TextField("Categoria", text: $draft.category)
                TextField("Link da imagem (opcional)", text: $draft.imageURL).textInputAutocapitalization(.never).keyboardType(.URL)
                Toggle("Clube pago", isOn: $draft.isPaid)
                if draft.isPaid { TextField("Valor (R$)", text: $draft.priceText).keyboardType(.decimalPad) }
                TextField("Limite de membros (vazio = ilimitado)", text: $draft.limitText).keyboardType(.numberPad)
                if draft.isPaid { Text("Clubes pagos ficam bloqueados no app até existir pagamento real.").font(.play(.footnote)).foregroundStyle(.secondary) }
            }
            .navigationTitle(club == nil ? "Novo clube" : "Editar clube")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar") { Task { if await model.saveClub(draft, editingID: club?.id) { dismiss() } } }.disabled(model.isWorking)
                }
            }
            .contentNotice(model)
        }
    }
}
