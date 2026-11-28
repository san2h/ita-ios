import SwiftUI

/// Sub-aba Caronas: ofertas abertas, pedido por chat e publicação de carona.
struct RidesView: View {
    @Environment(AppEnvironment.self) private var environment
    let model: RidesViewModel

    @State private var showForm = false
    @State private var closing: Ride?
    @State private var reportTarget: ReportTarget?
    @State private var blockCandidate: BlockCandidate?
    @State private var route: ChatRoute?
    @State private var requestingID: String?
    @State private var showLive = false

    private var userID: String? { environment.session.userID?.uuidString.lowercased() }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                SectionTitleBar(title: "Caronas", subtitle: "Combine a viagem com quem vai pro mesmo lado", actionTitle: "Oferecer") { showForm = true }
                Button { showLive = true } label: {
                    Label("Mapa ao vivo — motorista ou passageiro", systemImage: "location.viewfinder")
                        .font(.play(.subheadline, bold: true)).frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered).tint(.brandSecondary)
                .disabled(userID == nil)
                ListStateView(state: model.state, isEmpty: model.rides.isEmpty, emptyTitle: "Nenhuma carona aberta",
                              emptyText: "Ofereça uma carona e ajude quem precisa chegar.", symbol: "car",
                              retry: { Task { await model.load(userID: userID) } }) {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        if !model.todayRides.isEmpty {
                            Text("Caronas hoje").font(.play(.footnote, bold: true)).foregroundStyle(.secondary)
                            ForEach(model.todayRides) { ride in card(ride) }
                        }
                        if !model.scheduledRides.isEmpty {
                            Text("Agendadas").font(.play(.footnote, bold: true)).foregroundStyle(.secondary).padding(.top, 4)
                            ForEach(model.scheduledRides) { ride in card(ride) }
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
        .fullScreenCover(isPresented: $showLive) {
            LiveRidesView(model: environment.community.liveRides)
        }
        .sheet(isPresented: $showForm) {
            if let userID { RideFormSheet(model: model, userID: userID, userName: environment.profile.displayName) }
        }
        .confirmationDialog("Encerrar esta carona?", isPresented: Binding(get: { closing != nil }, set: { if !$0 { closing = nil } }),
                            titleVisibility: .visible) {
            Button("Encerrar", role: .destructive) {
                if let ride = closing, let userID { Task { await model.close(ride, userID: userID) } }
                closing = nil
            }
            Button("Cancelar", role: .cancel) { closing = nil }
        }
        .moderationDialogs(report: $reportTarget, block: $blockCandidate, moderation: model.moderation, userID: userID)
        .noticeAlert(Binding(get: { model.notice }, set: { model.notice = $0 }))
    }

    private func card(_ ride: Ride) -> some View {
        let own = ride.driverID == userID
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Label(ride.origin, systemImage: "circle.fill").font(.play(.subheadline, bold: true)).labelStyle(RouteLabelStyle(tint: .brand))
                    Label(ride.destination, systemImage: "mappin.circle.fill").font(.play(.subheadline, bold: true)).labelStyle(RouteLabelStyle(tint: .red))
                }
                Spacer()
                ListingMenu(isOwner: own, onEdit: nil, onDelete: { closing = ride },
                            onReport: { reportTarget = .listing(.ride, id: ride.id, ownerID: ride.driverID) },
                            onBlock: { blockCandidate = BlockCandidate(id: ride.driverID, name: ride.driverName) })
            }
            HStack(spacing: 14) {
                Label(ride.whenText, systemImage: "calendar")
                Label("\(ride.seats) vaga\(ride.seats == 1 ? "" : "s")", systemImage: "person.2")
                Text(ride.priceText).foregroundStyle(Color.brand).bold()
            }
            .font(.play(.caption)).foregroundStyle(.secondary)
            HStack {
                Text("Motorista: \(ride.driverName)").font(.play(.footnote)).foregroundStyle(.secondary)
                Spacer()
            }
            Button {
                guard let userID else { return }
                requestingID = ride.id
                Task {
                    route = await model.startChat(for: ride, userID: userID)
                    requestingID = nil
                }
            } label: {
                Group {
                    if requestingID == ride.id { ProgressView() } else { Text(own ? "Ver mensagens" : "Pedir carona") }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.brandPrimary)
            .disabled(requestingID != nil || ride.seats < 1 && !own)
        }
        .cardStyle()
    }
}

private struct RouteLabelStyle: LabelStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.icon.font(.system(size: 11)).foregroundStyle(tint)
            configuration.title
        }
    }
}

struct RideFormSheet: View {
    @Environment(\.dismiss) private var dismiss
    let model: RidesViewModel
    let userID: String
    let userName: String

    @State private var draft = RideDraft()

    var body: some View {
        NavigationStack {
            Form {
                Section("Trajeto") {
                    TextField("Saída (ex.: Itacaré)", text: $draft.origin)
                    TextField("Destino (ex.: Ilhéus)", text: $draft.destination)
                }
                Section("Quando") {
                    DatePicker("Dia", selection: $draft.day, in: Date()..., displayedComponents: .date)
                    DatePicker("Hora", selection: $draft.time, displayedComponents: .hourAndMinute)
                }
                Section("Vagas e preço") {
                    Stepper("Vagas: \(draft.seats)", value: $draft.seats, in: 1...8)
                    TextField("Preço por vaga em R$ (vazio = grátis)", text: $draft.price).keyboardType(.decimalPad)
                }
                Section {
                    Button {
                        Task { if await model.create(draft, userID: userID, userName: userName) { dismiss() } }
                    } label: {
                        Group { if model.isSaving { ProgressView() } else { Text("Publicar carona") } }.frame(maxWidth: .infinity)
                    }
                    .disabled(!draft.isValid || model.isSaving)
                }
            }
            .navigationTitle("Oferecer carona")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } } }
        }
    }
}
