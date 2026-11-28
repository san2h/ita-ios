import SwiftUI

/// Sub-aba Mercado: anúncios de venda e troca entre moradores.
struct MarketView: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var model: MarketViewModel
    @State private var showForm = false
    @State private var selected: MarketProduct?
    @State private var route: ChatRoute?

    init(model: MarketViewModel) { _model = State(initialValue: model) }

    private var userID: String? { environment.session.userID?.uuidString.lowercased() }
    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                SectionTitleBar(title: "Mercado", subtitle: "Compre, venda e troque em Itacaré", actionTitle: "Anunciar") { showForm = true }
                TextField("Buscar produto…", text: $model.query)
                    .padding(12)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                categoryChips
                ListStateView(state: model.state, isEmpty: model.products.isEmpty, emptyTitle: "Nada por aqui",
                              emptyText: model.query.isEmpty && model.category == nil ? "Seja o primeiro a anunciar." : "Nenhum anúncio com esse filtro.",
                              symbol: "bag", retry: { Task { await model.load(userID: userID) } }) {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(model.products) { product in
                            Button { selected = product } label: { productCard(product) }.buttonStyle(.plain)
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
            if let userID { ProductFormSheet(model: model, userID: userID, userName: environment.profile.displayName) }
        }
        .sheet(item: $selected) { product in
            ProductDetailSheet(product: product, model: model, userID: userID) { chat in
                selected = nil
                route = chat
            }
        }
        .noticeAlert(Binding(get: { model.notice }, set: { model.notice = $0 }))
    }

    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("Todos", selected: model.category == nil) { model.category = nil }
                ForEach(MarketOptions.categories) { option in
                    chip(option.title, selected: model.category == option.id) { model.category = option.id }
                }
            }
        }
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.play(.footnote, bold: true)).padding(.horizontal, 12).padding(.vertical, 7)
                .background(selected ? Color.brand : Color(.secondarySystemBackground), in: Capsule())
                .foregroundStyle(selected ? Color.white : Color.primary)
        }
    }

    private func productCard(_ product: MarketProduct) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            CoverImage(urlString: product.imageURL, symbol: "bag.fill", height: 120)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text(product.title).font(.play(.subheadline, bold: true)).lineLimit(2).multilineTextAlignment(.leading)
            Text(product.priceText).font(.play(.headline, bold: true)).foregroundStyle(Color.brand)
            Text(product.conditionText).font(.play(.caption)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ProductDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let product: MarketProduct
    let model: MarketViewModel
    let userID: String?
    let openChat: (ChatRoute) -> Void

    @State private var reportTarget: ReportTarget?
    @State private var blockCandidate: BlockCandidate?
    @State private var confirmDelete = false

    private var own: Bool { product.sellerID == userID }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    CoverImage(urlString: product.imageURL, symbol: "bag.fill", height: 240).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    Text(product.title).font(.play(.title2, bold: true))
                    HStack {
                        Text(product.priceText).font(.play(.title3, bold: true)).foregroundStyle(Color.brand)
                        Spacer()
                        Text(product.conditionText).font(.play(.footnote, bold: true)).padding(.horizontal, 10).padding(.vertical, 5)
                            .background(Color(.secondarySystemBackground), in: Capsule())
                    }
                    if !product.description.isEmpty { Text(product.description).font(.play(.body)).foregroundStyle(.secondary) }
                    Text("Anunciado por \(product.sellerName)").font(.play(.footnote)).foregroundStyle(.secondary)
                    Button { openChat(model.route(for: product)) } label: {
                        Text(own ? "Ver mensagens" : "Conversar com o vendedor").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.brandPrimary)
                    .disabled(userID == nil)
                }
                .padding(16)
            }
            .navigationTitle("Anúncio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fechar") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    ListingMenu(isOwner: own, onEdit: nil, onDelete: { confirmDelete = true },
                                onReport: { reportTarget = .listing(.product, id: product.id, ownerID: product.sellerID) },
                                onBlock: { blockCandidate = BlockCandidate(id: product.sellerID, name: product.sellerName) })
                }
            }
            .confirmationDialog("Encerrar este anúncio?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Encerrar", role: .destructive) {
                    if let userID { Task { await model.delete(product, userID: userID); dismiss() } }
                }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Ele será removido permanentemente.")
            }
            .moderationDialogs(report: $reportTarget, block: $blockCandidate, moderation: model.moderation, userID: userID)
        }
    }
}

struct ProductFormSheet: View {
    @Environment(\.dismiss) private var dismiss
    let model: MarketViewModel
    let userID: String
    let userName: String

    @State private var draft = MarketProductDraft()
    @State private var existing: [String] = []
    @State private var photos: [Data] = []

    var body: some View {
        NavigationStack {
            Form {
                Section("Anúncio") {
                    TextField("Título", text: $draft.title)
                    TextField("Descrição", text: $draft.description, axis: .vertical).lineLimit(3...8)
                    Picker("Tipo", selection: $draft.type) { ForEach(MarketOptions.types) { Text($0.title).tag($0.id) } }
                        .pickerStyle(.segmented)
                    if draft.type == "venda" { TextField("Preço em R$", text: $draft.price).keyboardType(.decimalPad) }
                    Picker("Categoria", selection: $draft.category) { ForEach(MarketOptions.categories) { Text($0.title).tag($0.id) } }
                    Picker("Estado", selection: $draft.condition) { ForEach(MarketOptions.conditions) { Text($0.title).tag($0.id) } }
                }
                Section("Foto") { PhotoField(existing: $existing, newPhotos: $photos, limit: 1) }
                Section {
                    Button {
                        Task { if await model.create(draft, photo: photos.first, userID: userID, userName: userName) { dismiss() } }
                    } label: {
                        Group { if model.isSaving { ProgressView() } else { Text("Publicar anúncio") } }.frame(maxWidth: .infinity)
                    }
                    .disabled(!draft.isValid || model.isSaving)
                }
            }
            .navigationTitle("Novo anúncio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } } }
        }
    }
}
