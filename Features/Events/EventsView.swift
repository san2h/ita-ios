import SwiftUI

struct EventsView: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var model: EventsViewModel
    @State private var path: [AppEvent] = []

    init(model: EventsViewModel) { _model = State(initialValue: model) }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 16) {
                    monthHeader
                    calendar
                    list
                }.padding()
            }
            .navigationTitle("Eventos")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: AppEvent.self) { event in
                EventDetailView(model: model.detail(for: event, userID: environment.session.userID?.uuidString.lowercased()))
            }
            .refreshable { await model.load() }
        }
        .task { await model.load() }
    }

    private var monthHeader: some View {
        HStack {
            Button { model.shiftMonth(-1) } label: { Image(systemName: "chevron.left") }.accessibilityLabel("Mês anterior")
            Spacer()
            Text(Self.monthTitle(model.month))
                .font(.play(.headline, bold: true))
            Spacer()
            Button { model.shiftMonth(1) } label: { Image(systemName: "chevron.right") }.accessibilityLabel("Próximo mês")
        }
        .padding(12).background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    /// "Novembro de 2026" (só a primeira letra maiúscula).
    static func monthTitle(_ date: Date) -> String {
        let text = date.formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "pt_BR")))
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    private var calendar: some View {
        let cells = EventCalendar.grid(for: model.month)
        let cal = EventCalendar.calendar
        return VStack(spacing: 6) {
            HStack { ForEach(Array(["D", "S", "T", "Q", "Q", "S", "S"].enumerated()), id: \.offset) { _, d in
                Text(d).font(.play(.caption2, bold: true)).foregroundStyle(.secondary).frame(maxWidth: .infinity)
            } }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                ForEach(Array(cells.enumerated()), id: \.offset) { _, day in
                    if let day {
                        let selected = model.selectedDay.map { cal.isDate($0, inSameDayAs: day) } ?? false
                        let today = cal.isDateInToday(day)
                        Button { model.selectedDay = selected ? nil : day } label: {
                            VStack(spacing: 2) {
                                Text("\(cal.component(.day, from: day))")
                                    .font(.play(.footnote, bold: selected || today))
                                Circle().fill(model.hasEvent(on: day) && !selected ? Color.partnerGold : .clear).frame(width: 5, height: 5)
                            }
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .background(selected ? Color.brand : (today ? Color.brand.opacity(0.15) : .clear), in: RoundedRectangle(cornerRadius: 10))
                            .foregroundStyle(selected ? Color.white : Color.primary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(day.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "pt_BR"))) + (model.hasEvent(on: day) ? ", tem evento" : ""))
                    } else { Color.clear.frame(minHeight: 40) }
                }
            }
        }
        .padding(12).background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20))
    }

    @ViewBuilder private var list: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(model.selectedDay.map { "Eventos em " + $0.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "pt_BR"))) } ?? "Eventos do mês")
                .font(.play(.footnote, bold: true)).foregroundStyle(Color.brandSecondary).textCase(.uppercase)
            if model.isLoading && model.events.isEmpty {
                ProgressView().frame(maxWidth: .infinity).padding(.vertical, 30)
            } else if model.loadFailed && model.events.isEmpty {
                ContentUnavailableView("Não foi possível carregar", systemImage: "wifi.slash",
                                       description: Text("Puxe para atualizar.")).frame(maxWidth: .infinity)
            } else if model.displayed.isEmpty {
                ContentUnavailableView("Nenhum evento neste período", systemImage: "calendar").frame(maxWidth: .infinity)
            } else {
                ForEach(model.displayed) { event in
                    Button { path.append(event) } label: { EventCard(event: event) }.buttonStyle(.plain)
                }
            }
        }
    }
}

struct EventCard: View {
    let event: AppEvent

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let url = event.imageURL {
                AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Color(.tertiarySystemFill) }
                    .frame(height: 140).clipped().accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(event.title).font(.play(.headline, bold: true))
                        Label(dateLine, systemImage: "clock").font(.play(.caption))
                        if let place = event.location, !place.isEmpty { Label(place, systemImage: "mappin.and.ellipse").font(.play(.caption)) }
                    }
                    Spacer()
                    Text(event.categoryTitle).font(.play(.caption2, bold: true)).padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Color.brand.opacity(0.15), in: Capsule())
                }
                if let text = event.description, !text.isEmpty {
                    Text(text).font(.play(.footnote)).foregroundStyle(.secondary).lineLimit(2)
                }
                Text(EventFormat.price(event)).font(.play(.subheadline, bold: true))
            }.padding(14)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20))
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    private var dateLine: String { EventFormat.shortDate(event) + (event.time.map { " · \($0)" } ?? "") }
}

enum EventFormat {
    static func shortDate(_ event: AppEvent) -> String {
        let p = event.dateText.split(separator: "-")
        return p.count == 3 ? "\(p[2])/\(p[1])" : event.dateText
    }

    static func longDate(_ event: AppEvent) -> String {
        guard let date = event.date else { return event.dateText }
        return date.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "pt_BR")))
    }

    static func price(_ event: AppEvent) -> String {
        if event.isFree { return "Gratuito" }
        guard let price = event.price else { return "Valor a confirmar" }
        return price.formatted(.currency(code: "BRL").locale(Locale(identifier: "pt_BR")))
    }
}

struct EventDetailView: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var model: EventDetailViewModel
    @State private var scanning = false

    init(model: EventDetailViewModel) { _model = State(initialValue: model) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let url = model.event.imageURL {
                    AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Color(.tertiarySystemFill) }
                        .frame(height: 220).clipped().clipShape(RoundedRectangle(cornerRadius: 20)).accessibilityHidden(true)
                }
                Text(model.event.categoryTitle).font(.play(.caption, bold: true)).padding(.horizontal, 10).padding(.vertical, 4)
                    .background(Color.brand.opacity(0.15), in: Capsule())
                Text(model.event.title).font(.play(.title2, bold: true))
                social
                access
                info
                rules
            }.padding()
        }
        .navigationTitle("Evento")
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.load() }
        .fullScreenCover(isPresented: $scanning) {
            FriendQRScannerSheet(onScan: { code in
                scanning = false
                Task { await model.checkIn(qr: code) }
            }, hint: "Aponte para o QR Code do +iTA no local do evento.")
        }
        .alert(resultTitle, isPresented: Binding(get: { model.checkInResult != nil }, set: { if !$0 { model.clearCheckInResult() } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(resultMessage) }
        .alert("Aviso", isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.clearNotice() } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(model.notice ?? "") }
    }

    private func requireLogin(_ action: @escaping () async -> Void) {
        if model.isSignedIn { Task { await action() } } else { environment.isPresentingLogin = true }
    }

    private var social: some View {
        HStack(spacing: 16) {
            Button { requireLogin { await model.toggleLike() } } label: {
                Label("\(model.likes)", systemImage: model.isLiked ? "heart.fill" : "heart").foregroundStyle(model.isLiked ? .red : .secondary)
            }.accessibilityLabel(model.isLiked ? "Descurtir, \(model.likes) curtidas" : "Curtir, \(model.likes) curtidas")
            Label("\(model.followers)", systemImage: "person.2").foregroundStyle(.secondary)
                .accessibilityLabel("\(model.followers) seguidores")
            Spacer()
            Button { requireLogin { await model.toggleFollow() } } label: {
                Text(model.isFollowing ? "Seguindo" : "Seguir evento").font(.play(.footnote, bold: true))
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(model.isFollowing ? Color(.tertiarySystemFill) : Color.brand, in: Capsule())
                    .foregroundStyle(model.isFollowing ? Color.primary : Color.white)
            }
        }
        .font(.play(.subheadline, bold: true))
        .padding(12).background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    @ViewBuilder private var access: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("ACESSO AO EVENTO").font(.play(.caption2, bold: true)).foregroundStyle(Color.brandSecondary)
            if let ticket = model.ticket {
                Label(ticket.isUsed ? "Presença confirmada" : (model.event.isFree ? "Inscrição confirmada" : "Ingresso garantido"),
                      systemImage: "checkmark.seal.fill").font(.play(.headline, bold: true)).foregroundStyle(Color.brand)
                if !model.event.isFree {
                    QRCodeView(text: ticket.id, size: 180, label: "QR Code do ingresso").opacity(ticket.isUsed ? 0.3 : 1).frame(maxWidth: .infinity)
                    Text("Apresente este QR Code na entrada.").font(.play(.footnote)).foregroundStyle(.secondary)
                } else {
                    Text("Sua presença está registrada.").font(.play(.footnote)).foregroundStyle(.secondary)
                }
            } else {
                Text(EventFormat.price(model.event)).font(.play(.title3, bold: true))
                if model.event.isFree {
                    Text("Ganhe +\(model.event.rewardXP) XP ao marcar presença no local.").font(.play(.footnote)).foregroundStyle(Color.brand)
                    Button { requireLogin { scanning = true } } label: { Label("Escanear QR no local", systemImage: "qrcode.viewfinder") }
                        .buttonStyle(.brandPrimary).disabled(model.isWorking)
                } else {
                    Text("Ingressos são combinados diretamente com a organização do evento.").font(.play(.footnote)).foregroundStyle(.secondary)
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private var info: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("DETALHES").font(.play(.caption2, bold: true)).foregroundStyle(Color.brandSecondary)
            Text(model.event.description ?? "Nenhum detalhe adicional.").font(.play(.subheadline))
            Divider()
            Label(EventFormat.longDate(model.event), systemImage: "calendar")
            Label(model.event.time ?? "Horário não informado", systemImage: "clock")
            if let place = model.event.location, !place.isEmpty { Label(place, systemImage: "mappin.and.ellipse") }
        }
        .font(.play(.subheadline))
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private var rules: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("REGRAS DE ACESSO").font(.play(.caption2, bold: true)).foregroundStyle(Color.brandSecondary)
            if model.event.isFree {
                Text("Evento gratuito: encontre a placa com o QR Code do +iTA no local e escaneie no dia do evento para marcar presença e receber XP.")
            } else {
                Text("O ingresso digital fica disponível depois da confirmação com a organização. O QR Code é único e validado uma vez na portaria.")
            }
        }
        .font(.play(.footnote)).foregroundStyle(.secondary)
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private var resultTitle: String {
        switch model.checkInResult {
        case .success: "Presença validada!"
        case .alreadyDone: "Você já fez check-in"
        case .wrongCode: "QR Code inválido"
        case .notToday: "Ainda não é o dia"
        case .failed: "Não foi possível validar"
        case nil: ""
        }
    }

    private var resultMessage: String {
        switch model.checkInResult {
        case .success(let xp): xp > 0 ? "+\(xp) XP creditados." : "Presença registrada."
        case .alreadyDone: "Sua presença neste evento já estava registrada."
        case .wrongCode: "Esse QR Code não é deste evento."
        case .notToday: "A presença só pode ser marcada no dia do evento."
        case .failed: "Tente novamente em instantes."
        case nil: ""
        }
    }
}
