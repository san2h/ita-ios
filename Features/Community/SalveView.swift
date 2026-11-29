import CoreLocation
import SwiftUI

/// Sub-aba Salve!: rede de proteção (S.O.S), alertas dos seus contatos e Central de Ajuda.
struct SalveView: View {
    @Environment(AppEnvironment.self) private var environment
    let model: SalveViewModel

    @State private var showHelp = false
    @State private var pendingRemoval: SOSContact?
    @State private var reportTarget: ReportTarget?
    @State private var blockCandidate: BlockCandidate?
    @State private var resolving: SafetyAlert?

    private var userID: String? { environment.session.userID?.uuidString.lowercased() }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                helpCard
                emergencyNumbers
                alertsSection
                networkSection
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .task { if let userID { await model.load(userID: userID) } }
        .refreshable { if let userID { await model.load(userID: userID) } }
        .sheet(isPresented: $showHelp) {
            if let userID { HelpCenterSheet(model: model, userID: userID, userName: environment.profile.displayName) }
        }
        .confirmationDialog(pendingRemoval?.status == .accepted ? "Remover da rede S.O.S?" : "Cancelar o convite?",
                            isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }), titleVisibility: .visible) {
            Button(pendingRemoval?.status == .accepted ? "Remover" : "Cancelar convite", role: .destructive) {
                if let contact = pendingRemoval, let userID { Task { await model.toggle(contact, userID: userID) } }
                pendingRemoval = nil
            }
            Button("Voltar", role: .cancel) { pendingRemoval = nil }
        } message: {
            Text(pendingRemoval?.status == .accepted ? "Vocês continuam sendo amigos; só deixam de se avisar em emergências." : "O convite de proteção que você enviou será cancelado.")
        }
        .confirmationDialog("Encerrar este alerta?", isPresented: Binding(get: { resolving != nil }, set: { if !$0 { resolving = nil } }),
                            titleVisibility: .visible) {
            Button("Situação resolvida") {
                if let alert = resolving, let userID { Task { await model.resolve(alert, userID: userID) } }
                resolving = nil
            }
            Button("Voltar", role: .cancel) { resolving = nil }
        }
        .moderationDialogs(report: $reportTarget, block: $blockCandidate, moderation: model.moderation, userID: userID)
        .noticeAlert(Binding(get: { showHelp ? nil : model.notice }, set: { model.notice = $0 }))
    }

    // MARK: Central de Ajuda

    private var helpCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "light.beacon.max.fill").font(.system(size: 34)).foregroundStyle(.white)
            Text("Central de Ajuda").font(.play(.title3, bold: true)).foregroundStyle(.white)
            Text("Avise a sua rede de proteção quando precisar.").font(.play(.footnote)).foregroundStyle(.white.opacity(0.9))
            Button { showHelp = true } label: {
                Text("Pedir ajuda").font(.play(.headline, bold: true)).frame(maxWidth: .infinity, minHeight: 48)
                    .background(.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous)).foregroundStyle(Color.red)
            }
            .disabled(userID == nil)
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(LinearGradient(colors: [Color(hex: 0xDC2626), Color(hex: 0xF87171)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var emergencyNumbers: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Em risco real, ligue").font(.play(.footnote, bold: true)).foregroundStyle(.secondary)
            HStack(spacing: 8) {
                call("Polícia", "190", "shield.fill")
                call("SAMU", "192", "cross.case.fill")
                call("Bombeiros", "193", "flame.fill")
            }
            Text("O +iTA ainda não envia notificações push: seus contatos veem o alerta ao abrir o app. Por isso, em emergência, ligue também.")
                .font(.play(.caption)).foregroundStyle(.secondary)
        }
    }

    private func call(_ title: String, _ number: String, _ symbol: String) -> some View {
        Link(destination: URL(string: "tel://\(number)")!) {
            VStack(spacing: 2) {
                Image(systemName: symbol)
                Text("\(title) \(number)").font(.play(.caption, bold: true)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .foregroundStyle(.primary)
        .accessibilityLabel("Ligar para \(title), \(number)")
    }

    // MARK: Alertas

    @ViewBuilder
    private var alertsSection: some View {
        let alerts = userID.map(model.alerts(for:)) ?? []
        VStack(alignment: .leading, spacing: 10) {
            CardTitle(text: "Alertas ativos", symbol: "exclamationmark.triangle.fill", tint: .red)
            if let detail = model.errorDetail {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Não foi possível carregar tudo", systemImage: "wifi.exclamationmark").font(.play(.footnote, bold: true))
                    Text(detail).font(.play(.caption)).foregroundStyle(.secondary).textSelection(.enabled)
                    Button("Tentar de novo") { if let userID { Task { await model.load(userID: userID) } } }.font(.play(.footnote, bold: true))
                }
            }
            if alerts.isEmpty && model.errorDetail == nil {
                Text(model.state == .loading ? "Carregando…" : "Nenhum alerta ativo. Tudo tranquilo por aqui.")
                    .font(.play(.footnote)).foregroundStyle(.secondary)
            }
            ForEach(alerts) { alert in alertCard(alert) }
        }
    }

    private func alertCard(_ alert: SafetyAlert) -> some View {
        let own = alert.userID == userID
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(alert.title).font(.play(.headline, bold: true)).foregroundStyle(alert.urgency == .critical ? Color.red : Color.primary)
                Spacer()
                Text(alert.urgency.title).font(.system(size: 10, weight: .bold)).padding(.horizontal, 8).padding(.vertical, 3)
                    .background(urgencyColor(alert.urgency).opacity(0.18), in: Capsule()).foregroundStyle(urgencyColor(alert.urgency))
                if !own {
                    Menu {
                        Button { reportTarget = .alert(id: alert.id, ownerID: alert.userID) } label: { Label("Denunciar", systemImage: "exclamationmark.bubble") }
                        Button(role: .destructive) { blockCandidate = BlockCandidate(id: alert.userID, name: alert.userName) } label: { Label("Bloquear usuário", systemImage: "hand.raised") }
                    } label: { Image(systemName: "ellipsis.circle").foregroundStyle(.secondary) }
                }
            }
            Text(own ? "Você" : alert.userName).font(.play(.footnote, bold: true))
            if !alert.description.isEmpty { Text(alert.description).font(.play(.subheadline)).foregroundStyle(.secondary) }
            HStack(spacing: 12) {
                if let date = alert.createdAt {
                    Label(date.formatted(.relative(presentation: .named)), systemImage: "clock").font(.play(.caption)).foregroundStyle(.secondary)
                }
                if let lat = alert.latitude, let lon = alert.longitude, let url = URL(string: "http://maps.apple.com/?ll=\(lat),\(lon)&q=Alerta") {
                    Link(destination: url) { Label("Ver no mapa", systemImage: "map").font(.play(.caption, bold: true)) }
                }
                Spacer()
                if own {
                    Button("Encerrar") { resolving = alert }.font(.play(.caption, bold: true)).buttonStyle(.bordered).tint(.green)
                }
            }
        }
        .cardStyle()
    }

    private func urgencyColor(_ urgency: AlertUrgency) -> Color {
        switch urgency {
        case .low: .blue
        case .medium: .orange
        case .high: Color(hex: 0xEA580C)
        case .critical: .red
        }
    }

    // MARK: Rede

    private var networkSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardTitle(text: "Minha rede S.O.S", symbol: "shield.lefthalf.filled", tint: .brand)
            Text("Pessoas que você avisa (e que te avisam) em emergências. Só amigos aceitos entram aqui.")
                .font(.play(.footnote)).foregroundStyle(.secondary)
            if model.network.isEmpty {
                Text("Você ainda não tem amigos. Troque o QR \"Meu ID\" no Painel para conectar.").font(.play(.footnote)).foregroundStyle(.secondary)
            }
            ForEach(model.network) { contact in contactRow(contact) }
        }
    }

    private func contactRow(_ contact: SOSContact) -> some View {
        let me = userID ?? ""
        return HStack(spacing: 12) {
            RemoteImage(urlString: contact.avatarURL) {
                Color.brand.opacity(0.18).overlay(Image(systemName: "person.fill").foregroundStyle(Color.brand))
            }
            .frame(width: 44, height: 44)
            .clipShape(Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(contact.name).font(.play(.body, bold: true))
                Text(statusText(contact, me: me)).font(.play(.caption)).foregroundStyle(.secondary)
            }
            Spacer()
            Button(actionTitle(contact, me: me)) {
                if contact.status == .accepted || contact.isOutgoingInvite(me: me) { pendingRemoval = contact }
                else if let userID { Task { await model.toggle(contact, userID: userID) } }
            }
            .font(.play(.footnote, bold: true))
            .buttonStyle(.bordered)
            .tint(contact.status == .accepted ? Color.red : Color.brand)
        }
        .cardStyle()
    }

    private func statusText(_ contact: SOSContact, me: String) -> String {
        switch contact.status {
        case .accepted: "Na sua rede de proteção"
        case .pending: contact.isIncomingInvite(me: me) ? "Convidou você para a rede S.O.S" : "Convite enviado, aguardando"
        case .none: "Amigo"
        }
    }

    private func actionTitle(_ contact: SOSContact, me: String) -> String {
        switch contact.status {
        case .accepted: "Remover"
        case .pending: contact.isIncomingInvite(me: me) ? "Aceitar" : "Cancelar"
        case .none: "Convidar"
        }
    }
}

/// Folha da Central de Ajuda: escolher a gravidade e enviar.
struct HelpCenterSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppEnvironment.self) private var environment
    let model: SalveViewModel
    let userID: String
    let userName: String

    @State private var level: SOSLevel?
    @State private var description = ""
    @State private var selected: Set<String> = []
    @State private var progress: CGFloat = 0

    var body: some View {
        NavigationStack {
            Group {
                if let level { form(level) } else { levels }
            }
            .navigationTitle("Central de Ajuda")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if level == nil { Button("Fechar") { dismiss() } } else { Button("Voltar") { level = nil; progress = 0 } }
                }
            }
            .onAppear { environment.location.start() }
            .noticeAlert(Binding(get: { model.notice }, set: { model.notice = $0 }))
        }
    }

    private var coordinate: CLLocationCoordinate2D? { environment.location.location?.coordinate }

    private var levels: some View {
        List(SOSLevel.allCases) { item in
            Button { level = item } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title).font(.play(.headline, bold: true)).foregroundStyle(item == .critical ? Color.red : Color.primary)
                    Text(item.subtitle).font(.play(.footnote)).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }
        }
    }

    @ViewBuilder
    private func form(_ level: SOSLevel) -> some View {
        if level == .critical { critical } else { regular(level) }
    }

    private var critical: some View {
        VStack(spacing: 18) {
            Spacer()
            Text("Segure o botão por 6 segundos").font(.play(.title3, bold: true))
            Text(model.acceptedContacts.isEmpty
                 ? "Você ainda não tem ninguém na rede S.O.S. Ligue 190 ou 192."
                 : "Vamos avisar \(model.acceptedContacts.count) pessoa\(model.acceptedContacts.count == 1 ? "" : "s") da sua rede\(coordinate == nil ? " (sem localização: o GPS não está disponível)" : " com a sua localização").")
                .font(.play(.footnote)).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal, 24)
            ZStack {
                Circle().stroke(Color.red.opacity(0.2), lineWidth: 10)
                Circle().trim(from: 0, to: progress).stroke(Color.red, style: StrokeStyle(lineWidth: 10, lineCap: .round)).rotationEffect(.degrees(-90))
                Text(model.isSending ? "Enviando…" : "S.O.S").font(.play(.title2, bold: true)).foregroundStyle(Color.red)
            }
            .frame(width: 170, height: 170)
            .contentShape(Circle())
            .onLongPressGesture(minimumDuration: 6, maximumDistance: 80, perform: { Task { await sendCritical() } }, onPressingChanged: { pressing in
                if pressing { withAnimation(.linear(duration: 6)) { progress = 1 } } else { withAnimation(.easeOut(duration: 0.2)) { progress = 0 } }
            })
            .accessibilityLabel("Botão S.O.S crítico")
            .accessibilityHint("Segure por 6 segundos para enviar")
            .accessibilityAction(named: "Enviar S.O.S agora") { Task { await sendCritical() } }
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private func regular(_ level: SOSLevel) -> some View {
        Form {
            Section(level.title) {
                TextField("O que aconteceu?", text: $description, axis: .vertical).lineLimit(3...6)
            }
            Section("Quem avisar") {
                if model.acceptedContacts.isEmpty {
                    Text("Sua rede S.O.S está vazia. Convide amigos na aba Salve!.").font(.play(.footnote)).foregroundStyle(.secondary)
                }
                ForEach(model.acceptedContacts) { contact in
                    Toggle(contact.name, isOn: Binding(
                        get: { selected.contains(contact.contactID) },
                        set: { on in if on { selected.insert(contact.contactID) } else { selected.remove(contact.contactID) } }))
                }
                if !model.acceptedContacts.isEmpty {
                    Button(selected.count == model.acceptedContacts.count ? "Limpar seleção" : "Selecionar todos") {
                        selected = selected.count == model.acceptedContacts.count ? [] : Set(model.acceptedContacts.map(\.contactID))
                    }
                }
            }
            Section {
                Button {
                    Task {
                        if await model.send(level: level, description: description, notify: Array(selected), latitude: coordinate?.latitude,
                                            longitude: coordinate?.longitude, userID: userID, userName: userName) { dismiss() }
                    }
                } label: {
                    Group { if model.isSending { ProgressView() } else { Text("Enviar alerta") } }.frame(maxWidth: .infinity)
                }
                .disabled(model.isSending)
            } footer: {
                Text("Seus contatos veem o alerta ao abrir o +iTA. Em perigo real, ligue 190 ou 192.")
            }
        }
    }

    private func sendCritical() async {
        guard !model.isSending else { return }
        let ok = await model.send(level: .critical, description: "", notify: [], latitude: coordinate?.latitude,
                                  longitude: coordinate?.longitude, userID: userID, userName: userName)
        if ok { dismiss() } else { progress = 0 }
    }
}
