import SwiftUI

struct AtitudeView: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var model: AtitudeViewModel
    @State private var path: [AtitudeRoute] = []

    init(model: AtitudeViewModel) { _model = State(initialValue: model) }

    struct AtitudeRoute: Hashable { let kind: AtitudeKind; let item: AtitudeItem }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 14) {
                    Picker("Seção", selection: $model.kind) {
                        ForEach(AtitudeKind.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    list
                }
                .padding()
            }
            .navigationTitle("Atitude Positiva")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: AtitudeRoute.self) { route in
                AtitudeDetailView(model: model.detail(kind: route.kind, item: route.item,
                                                      userID: environment.session.userID?.uuidString.lowercased()))
            }
            .refreshable { await model.load(model.kind, force: true) }
            .task(id: model.kind) { await model.load(model.kind) }
        }
    }

    @ViewBuilder private var list: some View {
        if model.kind == .vaquinhas { DonationNotice() }
        if model.isLoading {
            ProgressView().frame(maxWidth: .infinity).padding(.vertical, 30)
        } else if model.hasFailed {
            ContentUnavailableView("Não foi possível carregar", systemImage: "wifi.slash", description: Text("Puxe para atualizar."))
        } else if model.items.isEmpty {
            ContentUnavailableView("Nada por aqui ainda", systemImage: model.kind.symbol)
        } else {
            ForEach(model.items) { item in
                Button { path.append(AtitudeRoute(kind: model.kind, item: item)) } label: { AtitudeCard(kind: model.kind, item: item) }
                    .buttonStyle(.plain)
            }
        }
    }
}

/// Aviso fixo das vaquinhas: o app só divulga, não recebe nem intermedeia dinheiro.
struct DonationNotice: View {
    var body: some View {
        Label("Divulgação de causas: o +iTACARÉ não recebe nem intermedeia doações. Para ajudar, fale diretamente com a organização.",
              systemImage: "info.circle.fill")
            .font(.play(.footnote))
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.brandSecondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
    }
}

struct AtitudeCard: View {
    let kind: AtitudeKind
    let item: AtitudeItem

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                Group {
                    if let url = item.bannerURL {
                        AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { kind.tint.opacity(0.25) }
                    } else { LinearGradient(colors: [kind.tint.opacity(0.5), kind.tint.opacity(0.15)], startPoint: .topLeading, endPoint: .bottomTrailing) }
                }
                .frame(height: 120).clipped().accessibilityHidden(true)
                Label(kind.singular, systemImage: kind.symbol).font(.play(.caption2, bold: true))
                    .padding(.horizontal, 8).padding(.vertical, 4).background(.ultraThinMaterial, in: Capsule()).padding(10)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(item.title).font(.play(.headline, bold: true)).lineLimit(2)
                if let line = subtitle { Text(line).font(.play(.caption, bold: true)).foregroundStyle(kind.tint).lineLimit(1) }
                if let status = item.status { StatusChip(text: status, tint: kind.tint) }
            }
            .padding(14)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20))
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    private var subtitle: String? {
        switch kind {
        case .ligas: item.details
        case .projetos: item.category.map { "Área: \($0)" }
        case .votacoes: item.endDate.map { "Encerra em \(EventFormat.longDate(AppEvent(id: "x", title: "x", dateText: EventCalendar.text(from: $0))))" }
        default: nil
        }
    }
}

struct StatusChip: View {
    let text: String
    let tint: Color
    var body: some View {
        Text(text).font(.play(.caption2, bold: true)).padding(.horizontal, 8).padding(.vertical, 3)
            .background(tint.opacity(0.15), in: Capsule()).foregroundStyle(tint)
    }
}

struct AtitudeDetailView: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var model: AtitudeDetailViewModel
    @State private var chessName = ""
    @State private var askingJoin = false

    init(model: AtitudeDetailViewModel) { _model = State(initialValue: model) }

    private var kind: AtitudeKind { model.kind }
    private var item: AtitudeItem { model.item }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let url = item.bannerURL {
                    AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { kind.tint.opacity(0.2) }
                        .frame(height: 200).clipped().clipShape(RoundedRectangle(cornerRadius: 20)).accessibilityHidden(true)
                }
                HStack {
                    Label(kind.singular, systemImage: kind.symbol).font(.play(.caption, bold: true)).foregroundStyle(kind.tint)
                    if let status = item.status { StatusChip(text: status, tint: kind.tint) }
                }
                Text(item.title).font(.play(.title2, bold: true))
                if kind == .vaquinhas { DonationNotice() }
                facts
                if let text = item.description, !text.isEmpty { Text(text).font(.play(.body)) }
                switch kind {
                case .votacoes: poll
                case .ligas: league
                default: EmptyView()
                }
                if !model.photos.isEmpty { mural }
                ShareLink(item: "\(kind.singular) no +iTACARÉ: \(item.title)") { Label("Compartilhar", systemImage: "square.and.arrow.up") }
                    .buttonStyle(.brandTinted)
            }
            .padding()
        }
        .navigationTitle(kind.singular)
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.load() }
        .alert("Aviso", isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.clearMessage() } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(model.message ?? "") }
        .alert("Entrar na liga", isPresented: $askingJoin) {
            TextField("Seu nick no Chess.com", text: $chessName).textInputAutocapitalization(.never).autocorrectionDisabled()
            Button("Enviar") { Task { await model.requestToJoin(chessUsername: chessName) } }
            Button("Cancelar", role: .cancel) {}
        } message: { Text("A organização aprova os participantes.") }
    }

    @ViewBuilder private var facts: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let d = item.details, kind == .ligas { Label(d, systemImage: "list.bullet") }
            if let p = item.prize, kind == .ligas { Label("Prêmio: \(p)", systemImage: "gift.fill") }
            if let c = item.category, kind == .projetos { Label("Área: \(c)", systemImage: "leaf.fill") }
            if let end = item.endDate, kind == .votacoes {
                Label("Encerramento: \(end.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "pt_BR"))))", systemImage: "calendar")
            }
        }.font(.play(.subheadline)).foregroundStyle(.secondary)
    }

    @ViewBuilder private var poll: some View {
        if let tally = model.tally {
            VStack(alignment: .leading, spacing: 10) {
                Text(model.isPollOpen ? "Escolha uma opção" : "Votação encerrada").font(.play(.headline, bold: true))
                ForEach(tally.options) { option in
                    let mine = model.myVote == option.id
                    Button { Task { await model.vote(option) } } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                if mine { Image(systemName: "checkmark.circle.fill").foregroundStyle(kind.tint) }
                                Text(option.text).font(.play(.body, bold: true)).multilineTextAlignment(.leading)
                                Spacer()
                                Text("\(tally.percent(for: option))%").font(.play(.subheadline, bold: true))
                            }
                            ProgressView(value: Double(tally.count(for: option)), total: Double(max(tally.total, 1))).tint(kind.tint)
                            Text("\(tally.count(for: option)) voto\(tally.count(for: option) == 1 ? "" : "s")").font(.play(.caption)).foregroundStyle(.secondary)
                        }
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(mine ? kind.tint.opacity(0.15) : Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain).disabled(!model.canVote)
                }
                if !model.isSignedIn && model.isPollOpen {
                    Button("Entre para votar") { environment.isPresentingLogin = true }.buttonStyle(.brandPrimary)
                } else if model.myVote != nil {
                    Text("Você já votou. Cada pessoa vota uma vez.").font(.play(.footnote)).foregroundStyle(.secondary)
                }
                Text("\(tally.total) voto\(tally.total == 1 ? "" : "s") no total").font(.play(.caption)).foregroundStyle(.secondary)
            }
        } else if model.isLoading { ProgressView() }
    }

    @ViewBuilder private var league: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Classificação").font(.play(.headline, bold: true))
            if model.ranking.isEmpty {
                Text("Ainda não há participantes aprovados.").font(.play(.footnote)).foregroundStyle(.secondary)
            }
            ForEach(Array(model.ranking.enumerated()), id: \.element.id) { index, athlete in
                HStack(spacing: 12) {
                    Text("\(index + 1)").font(.play(.headline, bold: true)).frame(width: 28)
                    AsyncImage(url: athlete.avatarURL) { $0.resizable().scaledToFill() } placeholder: { Image(systemName: "person.crop.circle.fill").resizable().foregroundStyle(.secondary) }
                        .frame(width: 38, height: 38).clipShape(Circle()).accessibilityHidden(true)
                    VStack(alignment: .leading) {
                        Text(athlete.name).font(.play(.body, bold: true))
                        Text("\(athlete.wins) vitórias · \(athlete.losses) derrotas").font(.play(.caption)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("\(athlete.points) pts").font(.play(.subheadline, bold: true))
                }
                .padding(10).background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
            }
            switch model.membership {
            case .approved: Label("Você participa desta liga", systemImage: "checkmark.seal.fill").foregroundStyle(Color.brand).font(.play(.subheadline, bold: true))
            case .pending: Label("Solicitação enviada, aguardando aprovação", systemImage: "hourglass").foregroundStyle(.secondary).font(.play(.subheadline, bold: true))
            case .none:
                if (item.status ?? "") == "Inscrições Abertas" {
                    Button { model.isSignedIn ? (askingJoin = true) : (environment.isPresentingLogin = true) } label: { Label("Quero participar", systemImage: "flag.checkered") }
                        .buttonStyle(.brandPrimary)
                }
            }
        }
    }

    private var mural: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Mural de fotos").font(.play(.headline, bold: true))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(model.photos, id: \.self) { url in
                        AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Color(.tertiarySystemFill) }
                            .frame(width: 180, height: 130).clipShape(RoundedRectangle(cornerRadius: 14)).accessibilityLabel("Foto do mural")
                    }
                }
            }
        }
    }
}
