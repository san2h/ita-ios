import Charts
import PhotosUI
import SwiftUI

private extension View {
    func businessNotice(_ model: AdminBusinessViewModel) -> some View {
        alert("Aviso", isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.clearNotice() } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(model.notice ?? "") }
    }
}

private func money(_ value: Double) -> String { value.formatted(.currency(code: "BRL").locale(Locale(identifier: "pt_BR"))) }

// MARK: Escolher comércio

struct AdminPlaceChooser: View {
    @Environment(\.dismiss) private var dismiss
    let content: AdminContentViewModel
    let onSelect: (AdminPlace) -> Void
    @State private var search = ""

    private var filtered: [AdminPlace] {
        let q = search.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? content.places : content.places.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        NavigationStack {
            List(filtered) { place in
                Button { onSelect(place); dismiss() } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(place.name).font(.play(.body, bold: true))
                        Text(place.category).font(.play(.caption)).foregroundStyle(.secondary)
                    }
                }.buttonStyle(.plain)
            }
            .overlay { if content.places.isEmpty && !content.isLoading { ContentUnavailableView("Nenhum comércio", systemImage: "storefront") } }
            .searchable(text: $search, prompt: "Buscar comércio")
            .navigationTitle("Comércio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fechar") { dismiss() } } }
            .task { if content.places.isEmpty { await content.loadPlaces() } }
        }
    }
}

// MARK: Novo aviso de promoção

struct PromotionNoticeSheet: View {
    @Environment(\.dismiss) private var dismiss
    let model: AdminContentViewModel
    @State private var draft = PromotionNoticeDraft()
    @State private var merchantName: String?
    @State private var choosing = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Comércio") {
                    Button { choosing = true } label: {
                        HStack { Text(merchantName ?? "Escolher comércio"); Spacer(); Image(systemName: "chevron.right").foregroundStyle(.secondary) }
                    }
                }
                Section("Aviso") {
                    TextField("Título (ex.: Cerveja em dobro até as 19h)", text: $draft.title)
                    TextField("Detalhes (opcional)", text: $draft.description, axis: .vertical).lineLimit(2...5)
                    TextField("Desconto (opcional, ex.: 2x1 ou 20%)", text: $draft.discountText)
                    Picker("Fica no ar por", selection: $draft.durationHours) {
                        ForEach(PromotionNoticeDraft.durations, id: \.self) { Text($0 == 1 ? "1 hora" : "\($0) horas").tag($0) }
                    }
                }
                Section {
                    Text("É só um aviso: aparece na Home do app como alerta com contagem regressiva e some quando o tempo acaba. Não há cobrança nem notificação push por enquanto.")
                        .font(.play(.footnote)).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Novo aviso")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Publicar") { Task { if await model.createPromotion(draft) { dismiss() } } }.disabled(model.isWorking)
                }
            }
            .sheet(isPresented: $choosing) { AdminPlaceChooser(content: model) { draft.merchantID = $0.id; merchantName = $0.name } }
            .alert("Aviso", isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.clearNotice() } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(model.notice ?? "") }
        }
    }
}

// MARK: Notas fiscais

private struct ShareFile: Identifiable { let id = UUID(); let url: URL }

private struct ActivityView: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: [url], applicationActivities: nil) }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct AdminReceiptsView: View {
    let model: AdminBusinessViewModel
    @State private var pickerItem: PhotosPickerItem?
    @State private var shareFile: ShareFile?

    var body: some View {
        @Bindable var model = model
        List {
            Section("Ler nota fiscal") {
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    Label(model.previewData == nil ? "Escolher foto da nota" : "Trocar foto", systemImage: "doc.text.viewfinder")
                }
                if model.isScanning { HStack { ProgressView(); Text("Lendo a nota no aparelho…").font(.play(.footnote)) } }
                if let data = model.previewData, let image = UIImage(data: data) {
                    Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 220).clipShape(RoundedRectangle(cornerRadius: 10))
                        .accessibilityLabel("Foto da nota selecionada")
                }
                if model.previewData != nil || !model.form.isEmpty {
                    TextField("Estabelecimento", text: $model.form.merchantName)
                    TextField("Valor total (ex.: 150,00)", text: $model.form.valueText).keyboardType(.decimalPad)
                    if !model.form.rawText.isEmpty {
                        DisclosureGroup("Texto lido") { Text(model.form.rawText).font(.play(.caption)).textSelection(.enabled) }
                    }
                    HStack {
                        Button("Salvar nota") { Task { _ = await model.saveReceipt() } }.buttonStyle(.borderedProminent).disabled(model.isSaving)
                        Button("Descartar", role: .destructive) { model.resetReceipt() }.buttonStyle(.bordered)
                    }
                }
                Text("A leitura é feita no seu aparelho (Apple Vision). Confira o valor antes de salvar.").font(.play(.footnote)).foregroundStyle(.secondary)
            }
            Section("Histórico (\(model.receipts.count)) · \(money(model.totalReceipts))") {
                if model.receipts.isEmpty && !model.isLoadingReceipts { Text("Nenhuma nota salva ainda.").foregroundStyle(.secondary) }
                ForEach(model.receipts) { receipt in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(receipt.merchantName).font(.play(.body, bold: true)).lineLimit(1)
                            if let date = receipt.createdAt {
                                Text(date.formatted(date: .abbreviated, time: .shortened)).font(.play(.caption)).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Text(money(receipt.totalValue)).font(.play(.body, bold: true))
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .navigationTitle("Notas fiscais")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { if let url = model.exportCSV() { shareFile = ShareFile(url: url) } } label: { Label("Exportar CSV", systemImage: "square.and.arrow.up") }
            }
        }
        .task { await model.loadReceipts() }
        .refreshable { await model.loadReceipts() }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) { await model.scan(imageData: data) }
                else { model.form = ReceiptForm() }
                pickerItem = nil
            }
        }
        .sheet(item: $shareFile) { ActivityView(url: $0.url) }
        .businessNotice(model)
    }
}

// MARK: Fidelidade

struct AdminFidelityView: View {
    let content: AdminContentViewModel
    let model: AdminBusinessViewModel
    @State private var place: AdminPlace?
    @State private var period: FidelityPeriod = .month
    @State private var choosing = false

    init(content: AdminContentViewModel, model: AdminBusinessViewModel, initialPlace: AdminPlace? = nil) {
        self.content = content; self.model = model; _place = State(initialValue: initialPlace)
    }

    var body: some View {
        List {
            Section {
                Button { choosing = true } label: {
                    HStack { Text(place?.name ?? "Escolher comércio"); Spacer(); Image(systemName: "chevron.right").foregroundStyle(.secondary) }
                }
                Picker("Período", selection: $period) { ForEach(FidelityPeriod.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented)
            }
            if place == nil {
                Section { Text("Escolha um comércio para ver quem frequenta, em quais horários e quem volta sempre.").foregroundStyle(.secondary) }
            } else if model.isLoadingReport && model.report == nil {
                Section { ProgressView() }
            } else if let report = model.report {
                summary(report)
                hours(report)
                customers()
            }
            Section {
                Text("Visitas do programa de fidelidade (1 por pessoa por dia). Criar o programa, promoções e avisos continua no painel web e na Gestão.")
                    .font(.play(.footnote)).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Fidelidade")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $choosing) { AdminPlaceChooser(content: content) { place = $0; model.clearReport() } }
        .task(id: "\(place?.id ?? "")|\(period.rawValue)") {
            guard let place else { return }
            await model.loadReport(merchantID: place.id, period: period)
        }
        .businessNotice(model)
    }

    @ViewBuilder private func summary(_ r: FidelityReport) -> some View {
        Section("Resumo") {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                tile("Clientes no programa", "\(r.members)", "person.2.fill")
                tile("Visitas no período", "\(r.visits)", "qrcode.viewfinder")
                tile("Voltaram (2+ visitas)", r.members == 0 ? "—" : "\(r.returning) (\(Int(r.returnRate.rounded()))%)", "arrow.triangle.2.circlepath")
                tile("Horário de pico", r.peakHour.map { String(format: "%02dh", $0) } ?? "—", "clock.fill")
                tile("Novos no período", "\(r.newMembers)", "person.badge.plus")
                tile("Brindes entregues", "\(r.redeemed)", "gift.fill")
            }
        }
    }

    private func tile(_ title: String, _ value: String, _ symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: symbol).font(.play(.caption)).foregroundStyle(.secondary)
            Text(value).font(.play(.title3, bold: true))
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(10)
        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func hours(_ r: FidelityReport) -> some View {
        Section("Visitas por horário") {
            if r.visits == 0 {
                Text("Nenhuma visita neste período.").foregroundStyle(.secondary)
            } else {
                Chart(Array(r.byHour.enumerated()), id: \.offset) { item in
                    BarMark(x: .value("Hora", item.offset), y: .value("Visitas", item.element))
                        .foregroundStyle(item.offset == r.peakHour ? Color.orange : Color.accentColor)
                }
                .chartXScale(domain: -1...24)
                .chartXAxis { AxisMarks(values: [0, 6, 12, 18]) { v in AxisGridLine(); AxisValueLabel { if let h = v.as(Int.self) { Text("\(h)h") } } } }
                .frame(height: 160)
                .accessibilityLabel("Gráfico de visitas por hora do dia")
                .accessibilityValue(r.peakHour.map { "Pico às \($0) horas" } ?? "")
            }
        }
    }

    @ViewBuilder private func customers() -> some View {
        Section("Clientes mais frequentes") {
            if model.customers.isEmpty { Text("Ninguém entrou no programa ainda.").foregroundStyle(.secondary) }
            ForEach(Array(model.customers.enumerated()), id: \.element.id) { index, c in
                HStack {
                    Text("\(index + 1)º").font(.play(.caption, bold: true)).frame(width: 28, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(c.level.emoji) \(c.name)").font(.play(.body, bold: true))
                        Text(c.isCardFull ? "Cartão cheio: tem brinde para retirar" : (c.lastVisit.map { "Última visita: \($0.formatted(date: .abbreviated, time: .omitted))" } ?? "Sem visitas ainda")).font(.play(.caption)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("\(c.visits) visita\(c.visits == 1 ? "" : "s")").font(.play(.footnote, bold: true))
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

// MARK: Portaria (dentro do formulário do evento)

struct AdminDoorSection: View {
    let model: AdminBusinessViewModel
    let eventID: String
    @State private var scanning = false

    var body: some View {
        Section("Portaria") {
            if let stats = model.ticketStats {
                LabeledContent("Ingressos", value: "\(stats.total)")
                LabeledContent("Já entraram", value: "\(stats.used) de \(stats.total)")
            }
            Button { scanning = true } label: { Label("Ler QR do ingresso", systemImage: "qrcode.viewfinder") }
                .disabled(model.isValidating)
                .task { await model.loadTicketStats(eventID: eventID) }
                .fullScreenCover(isPresented: $scanning) {
                    FriendQRScannerSheet(onScan: { code in
                        scanning = false
                        Task { await model.validate(scanned: code, eventID: eventID) }
                    }, hint: "Aponte para o QR do ingresso do cliente.")
                }
                .alert(model.doorResult?.success == true ? "Entrada liberada" : "Não liberar", isPresented: Binding(get: { model.doorResult != nil }, set: { if !$0 { model.clearDoorResult() } })) {
                    Button("OK", role: .cancel) {}
                } message: { Text(model.doorResult?.message ?? "") }
            if model.isValidating { ProgressView() }
        }
    }
}
