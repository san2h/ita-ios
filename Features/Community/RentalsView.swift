import SwiftUI

/// Sub-aba BnB: hospedagens de moradores e pousadas de Itacaré.
struct RentalsView: View {
    @Environment(AppEnvironment.self) private var environment
    let model: RentalsViewModel

    @State private var showForm = false
    @State private var editing: Rental?
    @State private var selected: Rental?
    @State private var route: ChatRoute?

    private var userID: String? { environment.session.userID?.uuidString.lowercased() }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                SectionTitleBar(title: "BnB", subtitle: "Hospedagens em Itacaré", actionTitle: "Anunciar") {
                    editing = nil
                    showForm = true
                }
                ListStateView(state: model.state, isEmpty: model.rentals.isEmpty, emptyTitle: "Nenhuma hospedagem ainda",
                              emptyText: "Anuncie o seu espaço para quem vem curtir Itacaré.", symbol: "house", detail: model.errorDetail,
                              retry: { Task { await model.load(userID: userID) } }) {
                    LazyVStack(spacing: 14) {
                        ForEach(model.rentals) { rental in
                            Button { selected = rental } label: { card(rental) }.buttonStyle(.plain)
                        }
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
            if let userID { RentalFormSheet(model: model, editing: editing, userID: userID, userName: environment.profile.displayName) }
        }
        .sheet(item: $selected) { rental in
            RentalDetailSheet(rental: rental, model: model, userID: userID,
                              onChat: { chat in selected = nil; route = chat },
                              onEdit: { editing = rental; selected = nil; showForm = true })
        }
        .noticeAlert(Binding(get: { model.notice }, set: { model.notice = $0 }))
    }

    private func card(_ rental: Rental) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            CoverImage(urlString: rental.coverURL, symbol: "house.fill", height: 170)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            HStack(alignment: .firstTextBaseline) {
                Text(rental.title).font(.play(.headline, bold: true)).lineLimit(1)
                Spacer()
                Label("\(rental.likesCount)", systemImage: "heart.fill").font(.play(.caption, bold: true)).foregroundStyle(.pink)
            }
            Text(rental.summaryText).font(.play(.caption)).foregroundStyle(.secondary)
            Text(rental.priceText).font(.play(.subheadline, bold: true)).foregroundStyle(Color.brand)
        }
    }
}

struct RentalDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let rental: Rental
    let model: RentalsViewModel
    let userID: String?
    let onChat: (ChatRoute) -> Void
    let onEdit: () -> Void

    @State private var reportTarget: ReportTarget?
    @State private var blockCandidate: BlockCandidate?
    @State private var confirmDelete = false

    private var own: Bool { rental.hostID == userID }
    /// Versão mais recente do anúncio (contadores atualizados após curtir/seguir).
    private var current: Rental { model.rentals.first { $0.id == rental.id } ?? rental }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    gallery
                    Text(current.title).font(.play(.title2, bold: true))
                    Text(current.priceText).font(.play(.title3, bold: true)).foregroundStyle(Color.brand)
                    Text(current.summaryText).font(.play(.subheadline)).foregroundStyle(.secondary)
                    if !current.address.isEmpty { Label(current.address, systemImage: "mappin.and.ellipse").font(.play(.subheadline)) }
                    HStack(spacing: 10) {
                        Button { if let userID { Task { await model.toggleLike(current, userID: userID) } } } label: {
                            Label("\(current.likesCount)", systemImage: model.liked.contains(rental.id) ? "heart.fill" : "heart").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.brandTinted)
                        Button { if let userID { Task { await model.toggleFollow(current, userID: userID) } } } label: {
                            Label(model.following.contains(rental.id) ? "Seguindo" : "Seguir", systemImage: "bell").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.brandTinted)
                    }
                    .disabled(userID == nil)
                    if !current.description.isEmpty { section("Sobre", current.description) }
                    if !current.amenities.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Comodidades").font(.play(.headline, bold: true))
                            FlowText(items: current.amenities)
                        }
                    }
                    section("Horários", "Check-in a partir de \(current.checkin) · Check-out até \(current.checkout)")
                    if !current.rules.isEmpty { section("Regras da casa", current.rules) }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Anfitrião: \(current.hostName)").font(.play(.headline, bold: true))
                        if !current.hostBio.isEmpty { Text(current.hostBio).font(.play(.subheadline)).foregroundStyle(.secondary) }
                        if !current.instagram.isEmpty { Text(current.instagram).font(.play(.footnote)).foregroundStyle(Color.brandSecondary) }
                    }
                    Button { onChat(model.route(for: current)) } label: {
                        Text(own ? "Ver mensagens" : "Falar com o anfitrião").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.brandPrimary)
                    .disabled(userID == nil)
                    Text("Valores, reservas e pagamento são combinados direto com o anfitrião pelo chat.")
                        .font(.play(.caption)).foregroundStyle(.secondary)
                }
                .padding(16)
            }
            .navigationTitle("Hospedagem")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fechar") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    ListingMenu(isOwner: own, onEdit: onEdit, onDelete: { confirmDelete = true },
                                onReport: { reportTarget = .listing(.rental, id: rental.id, ownerID: rental.hostID) },
                                onBlock: { blockCandidate = BlockCandidate(id: rental.hostID, name: rental.hostName) })
                }
            }
            .confirmationDialog("Remover esta hospedagem?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Remover", role: .destructive) {
                    if let userID { Task { await model.delete(rental, userID: userID); dismiss() } }
                }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Ela será removida permanentemente.")
            }
            .moderationDialogs(report: $reportTarget, block: $blockCandidate, moderation: model.moderation, userID: userID)
            .task { if let userID { await model.loadSocial(for: rental, userID: userID) } }
        }
    }

    private var gallery: some View {
        Group {
            if current.photoURLs.count > 1 {
                TabView {
                    ForEach(current.photoURLs, id: \.self) { url in
                        CoverImage(urlString: url, symbol: "house.fill", height: 240)
                    }
                }
                .tabViewStyle(.page)
                .frame(height: 240)
            } else {
                CoverImage(urlString: current.coverURL, symbol: "house.fill", height: 240)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func section(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.play(.headline, bold: true))
            Text(text).font(.play(.subheadline)).foregroundStyle(.secondary)
        }
    }
}

/// Lista de comodidades quebrando em várias linhas.
struct FlowText: View {
    let items: [String]

    var body: some View {
        Text(items.joined(separator: " · ")).font(.play(.subheadline)).foregroundStyle(.secondary)
    }
}

struct RentalFormSheet: View {
    @Environment(\.dismiss) private var dismiss
    let model: RentalsViewModel
    let editing: Rental?
    let userID: String
    let userName: String

    @State private var draft = RentalDraft()
    @State private var existing: [String] = []
    @State private var photos: [Data] = []

    var body: some View {
        NavigationStack {
            Form {
                Section("Anúncio") {
                    TextField("Título", text: $draft.title)
                    TextField("Descrição", text: $draft.description, axis: .vertical).lineLimit(3...8)
                    Picker("Tipo", selection: $draft.propertyType) { ForEach(RentalOptions.propertyTypes) { Text($0.title).tag($0.id) } }
                    TextField("Preço por noite em R$", text: $draft.price).keyboardType(.decimalPad)
                    TextField("Endereço ou região", text: $draft.address)
                    TextField("Instagram (opcional)", text: $draft.instagram).textInputAutocapitalization(.never).autocorrectionDisabled()
                }
                Section("Capacidade") {
                    Stepper("Hóspedes: \(draft.maxGuests)", value: $draft.maxGuests, in: 1...30)
                    Stepper("Quartos: \(draft.bedrooms)", value: $draft.bedrooms, in: 0...15)
                    Stepper("Camas: \(draft.beds)", value: $draft.beds, in: 1...30)
                    Stepper("Banheiros: \(draft.bathrooms)", value: $draft.bathrooms, in: 1...15)
                }
                Section("Comodidades") {
                    ForEach(RentalOptions.amenities, id: \.self) { item in
                        Toggle(item, isOn: Binding(
                            get: { draft.amenities.contains(item) },
                            set: { on in if on { draft.amenities.insert(item) } else { draft.amenities.remove(item) } }))
                    }
                }
                Section("Horários e regras") {
                    TextField("Check-in (ex.: 14:00)", text: $draft.checkin)
                    TextField("Check-out (ex.: 11:00)", text: $draft.checkout)
                    TextField("Regras da casa", text: $draft.rules, axis: .vertical).lineLimit(2...6)
                    TextField("Sobre o anfitrião", text: $draft.hostBio, axis: .vertical).lineLimit(2...6)
                }
                Section("Fotos") { PhotoField(existing: $existing, newPhotos: $photos) }
                Section {
                    Button {
                        Task {
                            if await model.save(draft, newPhotos: photos, keeping: existing, editing: editing, userID: userID, userName: userName) { dismiss() }
                        }
                    } label: {
                        Group { if model.isSaving { ProgressView() } else { Text(editing == nil ? "Publicar hospedagem" : "Salvar alterações") } }
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(!draft.isValid || model.isSaving)
                }
            }
            .navigationTitle(editing == nil ? "Nova hospedagem" : "Editar hospedagem")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } } }
            .onAppear {
                if let editing {
                    draft = RentalDraft(editing)
                    existing = editing.photoURLs
                }
            }
        }
    }
}
