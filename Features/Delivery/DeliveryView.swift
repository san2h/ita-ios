import CoreLocation
import MapKit
import SwiftUI

/// Sub-aba Delivery do +iTA: pedir uma entrega ou fazer entregas.
struct DeliveryView: View {
    @Environment(AppEnvironment.self) private var environment
    let model: DeliveryViewModel

    @State private var route: ChatRoute?
    @State private var showMap = false
    @State private var confirmCancel = false
    @State private var picking: PickTarget?

    enum PickTarget: Identifiable { case origin, destination; var id: Int { self == .origin ? 0 : 1 } }

    private var userID: String? { environment.session.userID?.uuidString.lowercased() }
    private var myCoordinate: CLLocationCoordinate2D? { environment.location.location?.coordinate }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                header
                if model.state == .idle || model.state == .loading && model.active == nil && model.pending.isEmpty && !model.courier.isCourier {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 160)
                } else if let active = model.active, let userID {
                    ActiveDeliveryCard(delivery: active, userID: userID, model: model, location: myCoordinate,
                                       openChat: { route = model.chatRoute(userID: userID) },
                                       openMap: { showMap = true }, cancel: { confirmCancel = true })
                } else {
                    Picker("Papel", selection: Binding(get: { model.role }, set: { model.role = $0 })) {
                        Text("Pedir entrega").tag(DeliveryViewModel.Role.client)
                        Text("Fazer entregas").tag(DeliveryViewModel.Role.courier)
                    }
                    .pickerStyle(.segmented)
                    if model.role == .client { requestForm } else { courierSection }
                }
                footer
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .navigationDestination(item: $route) { route in
            if let userID { ThreadChatView(model: environment.community.chat(for: route, userID: userID)) }
        }
        .task(id: userID) {
            guard let userID else { return }
            environment.location.start()
            while !Task.isCancelled {
                await model.load(userID: userID)
                try? await Task.sleep(for: .seconds(5))
            }
        }
        .sheet(item: $picking) { target in
            PlacePickerSheet(title: target == .origin ? "Local de coleta" : "Local de entrega",
                             start: (target == .origin ? model.draft.origin : model.draft.destination).map {
                                 CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
                             } ?? myCoordinate ?? AppConfig.itacareCenter) { place in
                if target == .origin { model.draft.origin = place } else { model.draft.destination = place }
            }
        }
        .sheet(isPresented: $showMap) {
            if let active = model.active { DeliveryMapSheet(delivery: active) }
        }
        .sheet(item: Binding(get: { model.ratingTarget }, set: { if $0 == nil { model.skipRating() } })) { target in
            if let userID { RatingSheet(delivery: target, onSubmit: { stars in Task { await model.rate(stars: stars, userID: userID) } },
                                        onSkip: { model.skipRating() }) }
        }
        .confirmationDialog("Cancelar esta entrega?", isPresented: $confirmCancel, titleVisibility: .visible) {
            Button("Cancelar entrega", role: .destructive) { if let userID { Task { await model.cancel(userID: userID) } } }
            Button("Voltar", role: .cancel) {}
        }
        .noticeAlert(Binding(get: { model.notice }, set: { model.notice = $0 }))
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Delivery").font(.play(.title3, bold: true))
            Text("Entregas entre moradores de Itacaré").font(.play(.footnote)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var footer: some View {
        Text("O valor e a forma de pagamento são combinados direto no chat entre as duas partes. Cardápios de restaurantes chegam em breve.")
            .font(.play(.caption)).foregroundStyle(.secondary).multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Cliente

    private var requestForm: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("O que vamos entregar?").font(.play(.headline, bold: true))
            TextField("Ex.: documentos, chave, encomenda", text: Binding(get: { model.draft.description }, set: { model.draft.description = $0 }))
                .textFieldStyle(.roundedBorder)
            placeRow(title: "Coleta", symbol: "circle.fill", tint: .green, place: model.draft.origin, target: .origin,
                     setAddress: { model.draft.origin?.address = $0 })
            placeRow(title: "Entrega", symbol: "mappin.circle.fill", tint: .red, place: model.draft.destination, target: .destination,
                     setAddress: { model.draft.destination?.address = $0 })
            Button {
                guard let userID else { return }
                Task { await model.requestDelivery(userID: userID) }
            } label: {
                Group { if model.isBusy { ProgressView() } else { Text("Pedir entrega") } }.frame(maxWidth: .infinity)
            }
            .buttonStyle(.brandPrimary)
            .disabled(!model.draft.isValid || model.isBusy)
        }
        .cardStyle()
    }

    private func placeRow(title: String, symbol: String, tint: Color, place: DeliveryPlace?, target: PickTarget,
                          setAddress: @escaping (String) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: symbol).font(.play(.caption, bold: true)).foregroundStyle(tint)
            if let place {
                TextField("Endereço", text: Binding(get: { place.address }, set: setAddress)).textFieldStyle(.roundedBorder)
                Button("Mudar no mapa") { picking = target }.font(.play(.footnote))
            } else {
                Button { picking = target } label: {
                    Label("Escolher no mapa", systemImage: "map").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
    }

    // MARK: Entregador

    @ViewBuilder private var courierSection: some View {
        if !model.courier.isCourier {
            courierRegistration
        } else if model.pending.isEmpty {
            ContentUnavailableView("Nenhum pedido aberto", systemImage: "shippingbox",
                                   description: Text("Quando alguém pedir uma entrega, ela aparece aqui."))
        } else {
            LazyVStack(spacing: 12) { ForEach(model.pending) { pendingCard($0) } }
        }
    }

    private var courierRegistration: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Faça entregas na vila").font(.play(.headline, bold: true))
            Text("Escolha seu veículo. Bike rende mais XP por entrega que moto. Seu cadastro não passa por verificação de documentos, e quem pede a entrega vê que você é um entregador sem verificação.")
                .font(.play(.footnote)).foregroundStyle(.secondary)
            Picker("Veículo", selection: Binding(get: { model.vehicleChoice }, set: { model.vehicleChoice = $0 })) {
                ForEach(CourierVehicle.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
            }
            .pickerStyle(.segmented)
            Toggle("Entendo que combino valor e entrega direto com o cliente e que sou responsável por ela.",
                   isOn: Binding(get: { model.acceptedTerms }, set: { model.acceptedTerms = $0 }))
                .font(.play(.footnote))
            Button {
                guard let userID else { return }
                Task { await model.registerCourier(userID: userID) }
            } label: {
                Group { if model.isBusy { ProgressView() } else { Text("Quero ser entregador") } }.frame(maxWidth: .infinity)
            }
            .buttonStyle(.brandPrimary)
            .disabled(!model.acceptedTerms || model.isBusy)
        }
        .cardStyle()
    }

    /// Endereços completos só aparecem depois de aceitar o pedido.
    private func pendingCard(_ delivery: Delivery) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(delivery.description).font(.play(.subheadline, bold: true))
            HStack(spacing: 14) {
                if let toPickup = DeliveryViewModel.pickupDistance(of: delivery, from: myCoordinate) {
                    Label("\(Self.km(toPickup)) até a coleta", systemImage: "location")
                }
                if let route = delivery.routeMeters { Label("\(Self.km(route)) de trajeto", systemImage: "arrow.triangle.swap") }
            }
            .font(.play(.caption)).foregroundStyle(.secondary)
            Text("Pedido de \(delivery.clientName)").font(.play(.footnote)).foregroundStyle(.secondary)
            Button {
                guard let userID else { return }
                Task { await model.accept(delivery, userID: userID) }
            } label: { Text("Aceitar entrega").frame(maxWidth: .infinity) }
                .buttonStyle(.brandPrimary).disabled(model.isBusy)
        }
        .cardStyle()
    }

    static func km(_ meters: Int) -> String {
        meters < 1000 ? "\(meters) m" : String(format: "%.1f km", Double(meters) / 1000).replacingOccurrences(of: ".", with: ",")
    }
}

private struct ActiveDeliveryCard: View {
    let delivery: Delivery
    let userID: String
    let model: DeliveryViewModel
    let location: CLLocationCoordinate2D?
    let openChat: () -> Void
    let openMap: () -> Void
    let cancel: () -> Void

    private var isClient: Bool { delivery.isClient(userID) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Entrega em andamento").font(.play(.headline, bold: true))
                    Text(delivery.status.text).font(.play(.footnote, bold: true)).foregroundStyle(Color.brand)
                }
                Spacer()
                Image(systemName: "shippingbox.fill").font(.title2).foregroundStyle(Color.brand)
            }
            Text(delivery.description).font(.play(.subheadline))
            addressRow("Coleta", delivery.originAddress, "circle.fill", .green)
            addressRow("Entrega", delivery.destAddress, "mappin.circle.fill", .red)
            if let other = isClient ? delivery.driverName : Optional(delivery.clientName) {
                Text(isClient ? "Entregador: \(other) · sem verificação de documentos" : "Cliente: \(other)")
                    .font(.play(.footnote)).foregroundStyle(.secondary)
            }
            if delivery.status != .pending {
                HStack(spacing: 8) {
                    Button(action: openMap) { Label("Mapa", systemImage: "map").frame(maxWidth: .infinity) }.buttonStyle(.bordered)
                    Button(action: openChat) { Label("Chat", systemImage: "message").frame(maxWidth: .infinity) }.buttonStyle(.bordered)
                }
            }
            primaryAction
            if delivery.status.isCancelable {
                Button("Cancelar entrega", role: .destructive, action: cancel).frame(maxWidth: .infinity).disabled(model.isBusy)
            }
        }
        .cardStyle()
    }

    @ViewBuilder private var primaryAction: some View {
        if !isClient && delivery.status == .accepted {
            actionButton("Já cheguei na coleta") { await model.arrived(at: location, userID: userID) }
        } else if !isClient && delivery.status == .arrived {
            Text("Aguardando o cliente confirmar que entregou o pacote a você.").font(.play(.footnote)).foregroundStyle(.secondary)
        } else if !isClient && delivery.status == .inTransit {
            actionButton("Finalizar entrega") { await model.complete(userID: userID) }
        } else if isClient && delivery.status == .arrived {
            actionButton("Confirmar retirada pelo entregador") { await model.confirmPickup(userID: userID) }
        }
    }

    private func actionButton(_ title: String, _ action: @escaping () async -> Void) -> some View {
        Button { Task { await action() } } label: {
            Group { if model.isBusy { ProgressView() } else { Text(title) } }.frame(maxWidth: .infinity)
        }
        .buttonStyle(.brandPrimary).disabled(model.isBusy)
    }

    private func addressRow(_ title: String, _ text: String, _ symbol: String, _ tint: Color) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: symbol).font(.system(size: 12)).foregroundStyle(tint).padding(.top, 3)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.play(.caption2, bold: true)).foregroundStyle(.secondary)
                Text(text).font(.play(.footnote))
            }
        }
    }
}

/// Pinos de coleta e entrega (posição de pessoas não é compartilhada).
private struct DeliveryMapSheet: View {
    @Environment(\.dismiss) private var dismiss
    let delivery: Delivery

    var body: some View {
        NavigationStack {
            Map {
                if let origin = delivery.origin { Marker("Coleta", systemImage: "shippingbox", coordinate: origin).tint(.green) }
                if let destination = delivery.destination { Marker("Entrega", systemImage: "flag.fill", coordinate: destination).tint(.red) }
            }
            .navigationTitle("Trajeto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fechar") { dismiss() } } }
        }
    }
}

private struct RatingSheet: View {
    let delivery: Delivery
    let onSubmit: (Int) -> Void
    let onSkip: () -> Void
    @State private var stars = 5

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Text("Como foi a entrega de \"\(delivery.description)\"?").font(.play(.headline, bold: true)).multilineTextAlignment(.center)
                HStack {
                    ForEach(1...5, id: \.self) { value in
                        Button { stars = value } label: {
                            Image(systemName: value <= stars ? "star.fill" : "star").font(.title).foregroundStyle(.yellow)
                        }
                        .accessibilityLabel("\(value) estrela\(value == 1 ? "" : "s")")
                    }
                }
                Button("Enviar avaliação") { onSubmit(stars) }.buttonStyle(.brandPrimary)
                Button("Agora não", action: onSkip)
            }
            .padding(24)
            .presentationDetents([.medium])
        }
    }
}

/// Escolhe um ponto movendo o mapa sob o pino central; o endereço vem do geocodificador e pode ser editado depois.
struct PlacePickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let start: CLLocationCoordinate2D
    let onPick: (DeliveryPlace) -> Void

    @State private var camera: MapCameraPosition
    @State private var center: CLLocationCoordinate2D
    @State private var isResolving = false

    init(title: String, start: CLLocationCoordinate2D, onPick: @escaping (DeliveryPlace) -> Void) {
        self.title = title; self.start = start; self.onPick = onPick
        _camera = State(initialValue: .region(MKCoordinateRegion(center: start, span: MKCoordinateSpan(latitudeDelta: 0.006, longitudeDelta: 0.006))))
        _center = State(initialValue: start)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Map(position: $camera)
                    .onMapCameraChange(frequency: .onEnd) { context in center = context.region.center }
                Image(systemName: "mappin").font(.system(size: 34)).foregroundStyle(.red).offset(y: -17).allowsHitTesting(false)
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    isResolving = true
                    Task {
                        let address = await Self.address(for: center)
                        onPick(DeliveryPlace(address: address, latitude: center.latitude, longitude: center.longitude))
                        isResolving = false
                        dismiss()
                    }
                } label: {
                    Group { if isResolving { ProgressView() } else { Text("Usar este ponto") } }.frame(maxWidth: .infinity)
                }
                .buttonStyle(.brandPrimary).padding(16).background(Color.surface)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } } }
        }
    }

    private static func address(for coordinate: CLLocationCoordinate2D) async -> String {
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let marks = try? await CLGeocoder().reverseGeocodeLocation(location, preferredLocale: Locale(identifier: "pt_BR"))
        if let mark = marks?.first {
            let street = [mark.thoroughfare, mark.subThoroughfare].compactMap { $0 }.joined(separator: ", ")
            let parts = [street, mark.subLocality ?? "", mark.locality ?? ""].filter { !$0.isEmpty }
            if !parts.isEmpty { return parts.joined(separator: " - ") }
        }
        return "Ponto escolhido no mapa"
    }
}
