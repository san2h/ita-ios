import SwiftUI

/// Painel administrativo (só aparece para `profiles.user_type = 'admin'`; as ações são validadas também no servidor).
struct AdminView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model: AdminViewModel
    let events: EventsViewModel
    let atitude: AtitudeViewModel
    let content: AdminContentViewModel
    let business: AdminBusinessViewModel

    init(model: AdminViewModel, events: EventsViewModel, atitude: AtitudeViewModel, content: AdminContentViewModel, business: AdminBusinessViewModel) {
        _model = State(initialValue: model); self.events = events; self.atitude = atitude; self.content = content; self.business = business
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Números") { metricsGrid }
                Section("Gestão") {
                    NavigationLink { AdminReportsView(model: model) } label: {
                        HStack {
                            Label("Denúncias", systemImage: "exclamationmark.bubble.fill")
                            Spacer()
                            if !model.openReports.isEmpty {
                                Text("\(model.openReports.count)").font(.play(.caption, bold: true)).padding(.horizontal, 8).padding(.vertical, 2)
                                    .background(Color.red, in: Capsule()).foregroundStyle(.white)
                            }
                        }
                    }
                    NavigationLink { AdminEventsView(model: model, events: events, business: business) } label: { Label("Eventos", systemImage: "calendar.badge.plus") }
                    NavigationLink { AdminAtitudeView(model: model, atitude: atitude) } label: { Label("Atitude Positiva", systemImage: "peacesign") }
                    NavigationLink { AdminPlacesView(model: content) } label: { Label("Locais e QR de check-in", systemImage: "storefront.fill") }
                    NavigationLink { AdminClaimsView(model: content) } label: { Label("Reivindicações", systemImage: "checkmark.seal.fill") }
                    NavigationLink { AdminPromotionsView(model: content) } label: { Label("Promoções", systemImage: "tag.fill") }
                    NavigationLink { AdminClubsView(model: content) } label: { Label("Clubes", systemImage: "person.3.fill") }
                    NavigationLink { AdminFidelityView(content: content, model: business) } label: { Label("Fidelidade", systemImage: "heart.text.square.fill") }
                    NavigationLink { AdminReceiptsView(model: business) } label: { Label("Notas fiscais (CSV)", systemImage: "doc.text.viewfinder") }
                }
                Section {
                    Text("Receber PIX pelo app (Mercado Pago) continua só no painel web.").font(.play(.footnote)).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Painel admin")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fechar") { dismiss() } } }
            .task { await model.load() }
            .refreshable { await model.load() }
            .overlay { if model.loadFailed && model.reports.isEmpty { ContentUnavailableView("Sem acesso ao painel", systemImage: "lock.slash", description: Text("Confira sua conexão e se sua conta é admin.")) } }
        }
    }

    @ViewBuilder private var metricsGrid: some View {
        let m = model.metrics
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            metric("Usuários", m?.users, "person.2.fill")
            metric("Comércios", m?.merchants, "storefront.fill")
            metric("Check-ins (30 dias)", m?.checkins30d, "qrcode.viewfinder")
            metric("Eventos futuros", m?.upcomingEvents, "calendar")
        }
    }

    private func metric(_ title: String, _ value: Int?, _ symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: symbol).font(.play(.caption)).foregroundStyle(.secondary)
            Text(value.map(String.init) ?? "—").font(.play(.title2, bold: true))
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(10)
        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}

struct AdminReportsView: View {
    let model: AdminViewModel
    @State private var removing: AdminReport?

    var body: some View {
        List {
            Section("Abertas (\(model.openReports.count))") {
                if model.openReports.isEmpty { Text("Nenhuma denúncia aberta.").foregroundStyle(.secondary) }
                ForEach(model.openReports) { row($0) }
            }
            if !model.closedReports.isEmpty {
                Section("Já analisadas") { ForEach(model.closedReports) { row($0) } }
            }
        }
        .navigationTitle("Denúncias")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await model.load() }
        .confirmationDialog("Remover o conteúdo denunciado?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible) {
            Button("Remover conteúdo", role: .destructive) { if let r = removing { Task { await model.removeContent(of: r) } } }
        } message: { Text("Isso apaga o conteúdo de forma definitiva.") }
        .alert("Aviso", isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.clearNotice() } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(model.notice ?? "") }
    }

    private func row(_ report: AdminReport) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(report.typeTitle).font(.play(.subheadline, bold: true))
                Spacer()
                if let date = report.createdAt { Text(date, style: .relative).font(.play(.caption)).foregroundStyle(.secondary) }
            }
            Text(report.reasonTitle).font(.play(.footnote))
            if let details = report.details { Text("“\(details)”").font(.play(.caption)).italic() }
            if let name = report.reportedName { Text("Denunciado: \(name)").font(.play(.caption)).foregroundStyle(.secondary) }
            if let name = report.reporterName { Text("Denunciante: \(name)").font(.play(.caption)).foregroundStyle(.secondary) }
            if report.isOpen {
                HStack {
                    if report.canRemoveContent {
                        Button("Remover", role: .destructive) { removing = report }.buttonStyle(.bordered)
                    }
                    Button("Resolvida") { Task { await model.review(report, status: "resolved") } }.buttonStyle(.bordered)
                    Button("Descartar") { Task { await model.review(report, status: "dismissed") } }.buttonStyle(.bordered)
                }.font(.play(.caption, bold: true)).disabled(model.isWorking)
            } else {
                Text(report.status == "dismissed" ? "Descartada" : "Resolvida").font(.play(.caption, bold: true)).foregroundStyle(.secondary)
            }
        }.padding(.vertical, 4)
    }
}

struct AdminEventsView: View {
    let model: AdminViewModel
    let events: EventsViewModel
    let business: AdminBusinessViewModel
    @State private var editing: AdminEventTarget?
    @State private var deleting: AppEvent?

    struct AdminEventTarget: Identifiable { let id = UUID(); let event: AppEvent? }

    var body: some View {
        List {
            ForEach(events.events) { event in
                Button { editing = AdminEventTarget(event: event) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(event.title).font(.play(.body, bold: true))
                        Text("\(EventFormat.shortDate(event)) · \(event.categoryTitle) · \(EventFormat.price(event))").font(.play(.caption)).foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
                .swipeActions { Button("Excluir", role: .destructive) { deleting = event } }
            }
        }
        .navigationTitle("Eventos")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .primaryAction) { Button { editing = AdminEventTarget(event: nil) } label: { Image(systemName: "plus") }.accessibilityLabel("Novo evento") } }
        .task { await events.load() }
        .sheet(item: $editing) { target in
            EventFormSheet(model: model, event: target.event, business: business) { await events.load() }
        }
        .confirmationDialog("Excluir este evento?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Excluir", role: .destructive) {
                if let e = deleting { Task { if await model.deleteEvent(id: e.id) { await events.load() } } }
            }
        }
    }
}

struct EventFormSheet: View {
    @Environment(\.dismiss) private var dismiss
    let model: AdminViewModel
    let event: AppEvent?
    let business: AdminBusinessViewModel
    let onSaved: () async -> Void
    @State private var draft: EventDraft
    @State private var date = Date()

    init(model: AdminViewModel, event: AppEvent?, business: AdminBusinessViewModel, onSaved: @escaping () async -> Void) {
        self.model = model; self.event = event; self.business = business; self.onSaved = onSaved
        let d = event.map(EventDraft.init) ?? EventDraft()
        _draft = State(initialValue: d)
        _date = State(initialValue: EventCalendar.date(from: d.dateText) ?? Date())
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Evento") {
                    TextField("Título", text: $draft.title)
                    TextField("Descrição", text: $draft.description, axis: .vertical).lineLimit(3...6)
                    DatePicker("Data", selection: $date, displayedComponents: .date)
                    TextField("Horário (ex.: 20:00)", text: $draft.time)
                    TextField("Local", text: $draft.location)
                    Picker("Categoria", selection: $draft.category) { ForEach(EventDraft.categories, id: \.self) { Text($0.capitalized).tag($0) } }
                    TextField("Link da imagem (opcional)", text: $draft.imageURL).textInputAutocapitalization(.never).keyboardType(.URL)
                }
                Section("Acesso") {
                    Toggle("Entrada gratuita", isOn: $draft.isFree)
                    if !draft.isFree { TextField("Valor (R$)", text: $draft.priceText).keyboardType(.decimalPad) }
                    Stepper("XP da presença: \(draft.rewardXP)", value: $draft.rewardXP, in: 0...1000, step: 10)
                }
                if let event {
                    Section("QR de presença") { AdminQRCard(title: event.title, payload: AdminQR.eventCode(eventID: event.id)) }
                    if !event.isFree { AdminDoorSection(model: business, eventID: event.id) }
                }
            }
            .navigationTitle(event == nil ? "Novo evento" : "Editar evento")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar") {
                        draft.dateText = EventCalendar.text(from: date)
                        Task { if await model.saveEvent(draft, editingID: event?.id) { await onSaved(); dismiss() } }
                    }.disabled(model.isWorking)
                }
            }
            .alert("Aviso", isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.clearNotice() } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(model.notice ?? "") }
        }
    }
}

struct AdminAtitudeView: View {
    let model: AdminViewModel
    let atitude: AtitudeViewModel
    @State private var kind: AtitudeKind = .ligas
    @State private var editing: Target?

    struct Target: Identifiable { let id = UUID(); let kind: AtitudeKind; let item: AtitudeItem? }

    var body: some View {
        List {
            Section { Picker("Seção", selection: $kind) { ForEach(AtitudeKind.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented) }
            Section {
                ForEach(atitude.itemsByKind[kind] ?? []) { item in
                    Button { editing = Target(kind: kind, item: item) } label: {
                        VStack(alignment: .leading) {
                            Text(item.title).font(.play(.body, bold: true))
                            if let s = item.status { Text(s).font(.play(.caption)).foregroundStyle(.secondary) }
                        }
                    }.buttonStyle(.plain)
                }
            }
        }
        .navigationTitle("Atitude Positiva")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .primaryAction) { Button { editing = Target(kind: kind, item: nil) } label: { Image(systemName: "plus") }.accessibilityLabel("Novo") } }
        .task(id: kind) { await atitude.load(kind, force: true) }
        .sheet(item: $editing) { target in
            AtitudeFormSheet(model: model, kind: target.kind, item: target.item) { await atitude.load(target.kind, force: true) }
        }
    }
}

struct AtitudeFormSheet: View {
    @Environment(\.dismiss) private var dismiss
    let model: AdminViewModel
    let kind: AtitudeKind
    let item: AtitudeItem?
    let onSaved: () async -> Void
    @State private var draft: AtitudeDraft
    @State private var requests: [LeagueRequest] = []
    @State private var newOption = ""
    @State private var endDate = Date()
    @State private var hasEnd = false

    init(model: AdminViewModel, kind: AtitudeKind, item: AtitudeItem?, onSaved: @escaping () async -> Void) {
        self.model = model; self.kind = kind; self.item = item; self.onSaved = onSaved
        let d = item.map(AtitudeDraft.init) ?? AtitudeDraft(kind: kind)
        _draft = State(initialValue: d)
        let end = EventCalendar.date(from: d.endDateText)
        _endDate = State(initialValue: end ?? Date())
        _hasEnd = State(initialValue: end != nil)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(kind.singular) {
                    TextField("Título", text: $draft.title)
                    TextField("Descrição", text: $draft.description, axis: .vertical).lineLimit(3...8)
                    Picker("Status", selection: $draft.status) {
                        ForEach(AtitudeDraft.statuses(for: kind) + (AtitudeDraft.statuses(for: kind).contains(draft.status) || draft.status.isEmpty ? [] : [draft.status]), id: \.self) { Text($0).tag($0) }
                    }
                    TextField("Link do banner (opcional)", text: $draft.bannerURL).textInputAutocapitalization(.never).keyboardType(.URL)
                    if kind == .ligas {
                        TextField("Formato e vagas", text: $draft.details)
                        TextField("Prêmio", text: $draft.prize)
                    }
                    if kind == .projetos { TextField("Área de atuação", text: $draft.category) }
                    if kind == .votacoes {
                        Toggle("Tem data de encerramento", isOn: $hasEnd)
                        if hasEnd { DatePicker("Encerra em", selection: $endDate, displayedComponents: .date) }
                    }
                }
                if kind == .vaquinhas {
                    Section { Text("Vaquinhas são só divulgação. Escreva na descrição como ajudar (site, contato da ONG).").font(.play(.footnote)).foregroundStyle(.secondary) }
                }
                if let item, kind == .votacoes {
                    Section("Nova opção de voto") {
                        TextField("Texto da opção", text: $newOption)
                        Button("Adicionar opção") { Task { if await model.addOption(pollID: item.id, text: newOption) { newOption = "" } } }.disabled(newOption.isEmpty)
                    }
                }
                if let item, kind == .ligas {
                    Section("Solicitações de entrada") {
                        if requests.isEmpty { Text("Nenhuma solicitação pendente.").foregroundStyle(.secondary) }
                        ForEach(requests) { request in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(request.name).font(.play(.body, bold: true))
                                    if let nick = request.chessUsername { Text(nick).font(.play(.caption)).foregroundStyle(.secondary) }
                                }
                                Spacer()
                                Button("Aprovar") { Task { if await model.decide(request, approve: true) { requests.removeAll { $0.id == request.id } } } }.buttonStyle(.bordered)
                                Button("Recusar", role: .destructive) { Task { if await model.decide(request, approve: false) { requests.removeAll { $0.id == request.id } } } }.buttonStyle(.bordered)
                            }.font(.play(.caption, bold: true))
                        }
                        if (item.status ?? "") == "Inscrições Abertas" {
                            Button("Iniciar liga") { Task { if await model.startLeague(item.id) { await onSaved(); dismiss() } } }
                        }
                    }
                }
            }
            .navigationTitle(item == nil ? "Novo(a) \(kind.singular.lowercased())" : "Editar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar") {
                        draft.endDateText = kind == .votacoes && hasEnd ? EventCalendar.text(from: endDate) : ""
                        Task { if await model.saveAtitude(kind: kind, draft: draft, editingID: item?.id) { await onSaved(); dismiss() } }
                    }.disabled(model.isWorking)
                }
            }
            .task { if let item, kind == .ligas { requests = await model.leagueRequests(item.id) } }
            .alert("Aviso", isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.clearNotice() } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(model.notice ?? "") }
        }
    }
}
