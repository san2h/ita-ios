import MapKit
import SwiftUI

/// Mapa de Itacaré: pinos de parceiros e locais públicos, pontos dos demais comércios,
/// filtro por categoria, busca, lista por distância e detalhe em folha.
struct MapScreen: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var model: MapViewModel
    @State private var position: MapCameraPosition = .region(Self.region(around: AppConfig.itacareCenter, span: 0.06))
    @State private var didCenterOnUser = false
    /// Extensão vertical visível do mapa (graus). Define se os nomes dos pontos pequenos aparecem.
    @State private var visibleSpan = 0.06

    /// Abaixo disso (≈ 2,7 km de altura de tela) os nomes aparecem; acima, só os pontos.
    private static let nameSpanThreshold = 0.025

    init(model: MapViewModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        @Bindable var model = model

        content
            .overlay { emptyState }
            .navigationTitle("Mapa")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $model.searchText, prompt: "Buscar comércio ou categoria")
            .safeAreaInset(edge: .top, spacing: 0) { topBar }
            .toolbar { toolbarContent }
            .task { await model.load() }
            .onAppear {
                environment.location.start()
                applyPendingCategory()
            }
            .onChange(of: environment.pendingMapCategory) { applyPendingCategory() }
            .onDisappear { environment.location.stop() }
            .onChange(of: environment.location.location) { _, newLocation in
                centerOnUserIfNearby(newLocation)
            }
            .sheet(item: $model.selectedMerchant) { merchant in
                MerchantDetailSheet(
                    merchant: merchant,
                    distanceText: distanceText(for: merchant),
                    onRequestLogin: requestLogin
                )
            }
    }

    /// Aplica o filtro pedido pelo Guia IA (`[MAP:categoria|…]`) e volta para o mapa; consome o pedido.
    private func applyPendingCategory() {
        guard let category = environment.pendingMapCategory else { return }
        environment.pendingMapCategory = nil
        model.searchText = ""
        model.selectedCategory = category
        model.mode = .map
    }

    // MARK: Conteúdo

    @ViewBuilder
    private var content: some View {
        switch model.mode {
        case .map: mapView
        case .list: listView
        }
    }

    private var mapView: some View {
        Map(position: $position) {
            UserAnnotation()
            ForEach(model.pins) { pin in
                Annotation(pin.merchant.name, coordinate: pin.coordinate, anchor: pin.merchant.usesLargePin ? .bottom : .center) {
                    Button {
                        select(pin)
                    } label: {
                        MerchantPin(merchant: pin.merchant, showsName: visibleSpan < Self.nameSpanThreshold)
                    }
                    .buttonStyle(.plain)
                }
                .annotationTitles(.hidden)
            }
        }
        .onMapCameraChange(frequency: .onEnd) { context in
            visibleSpan = context.region.span.latitudeDelta
        }
        .mapStyle(model.layer == .standard
                  ? .standard(pointsOfInterest: .excludingAll)
                  : .hybrid(pointsOfInterest: .excludingAll))
        .mapControls {
            MapUserLocationButton()
            MapCompass()
            MapScaleView()
        }
    }

    private var listView: some View {
        List(model.listItems(from: environment.location.location)) { item in
            Button {
                model.selectedMerchant = item.merchant
            } label: {
                HStack(spacing: 12) {
                    MerchantLogo(merchant: item.merchant, emojiSize: 22)
                        .frame(width: 48, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.merchant.name).font(.play(.headline))
                        Text(item.merchant.category ?? "Local")
                            .font(.play(.footnote))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let distance = item.distance {
                        Text(DistanceFormatter.text(meters: distance))
                            .font(.play(.footnote, bold: true))
                            .foregroundStyle(Color.brand)
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .listRowBackground(Color.clear)
        }
        .listStyle(.plain)
        .nightBackground()
        .refreshable { await model.load() }
    }

    // MARK: Barra superior (chips + aviso offline)

    private var topBar: some View {
        VStack(spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(MerchantFilter.chips) { chip in
                        chipButton(chip)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
            }
            if model.isOffline {
                Label("Sem conexão — mostrando dados salvos", systemImage: "wifi.slash")
                    .font(.play(.caption, bold: true))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.ultraThinMaterial, in: Capsule())
                    .accessibilityElement(children: .combine)
            }
        }
    }

    private func chipButton(_ chip: CategoryChip) -> some View {
        let isSelected = model.selectedCategory == chip.id
        return Button {
            model.selectedCategory = chip.id
        } label: {
            Label(chip.label, systemImage: chip.symbol)
                .font(.play(.footnote, bold: true))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .background {
                    if isSelected {
                        Capsule().fill(Color.brand)
                    } else {
                        Capsule().fill(.ultraThinMaterial)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: Barra de ferramentas

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                model.mode = model.mode == .map ? .list : .map
            } label: {
                Image(systemName: model.mode == .map ? "list.bullet" : "map")
            }
            .accessibilityLabel(model.mode == .map ? "Ver lista" : "Ver mapa")
        }
        if model.mode == .map {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Camada do mapa", selection: $model.layer) {
                        ForEach(MapViewModel.Layer.allCases) { layer in
                            Text(layer.rawValue).tag(layer)
                        }
                    }
                } label: {
                    Image(systemName: "square.2.layers.3d")
                }
                .accessibilityLabel("Camada do mapa")
            }
        }
    }

    // MARK: Estados vazios

    @ViewBuilder
    private var emptyState: some View {
        if model.isLoading {
            ProgressView("Carregando comércios…")
                .font(.play(.footnote))
                .padding(20)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        } else if let error = model.loadError {
            ContentUnavailableView {
                Label("Sem dados", systemImage: "wifi.slash")
            } description: {
                Text(error)
            } actions: {
                Button("Tentar de novo") { Task { await model.load() } }
                    .buttonStyle(.bordered)
            }
            .background(Color.night)
        } else if model.filtered.isEmpty {
            if model.searchText.trimmingCharacters(in: .whitespaces).isEmpty {
                ContentUnavailableView("Nenhum local nesta categoria", systemImage: "mappin.slash")
                    .background(Color.night)
            } else {
                ContentUnavailableView.search(text: model.searchText)
                    .background(Color.night)
            }
        }
    }

    // MARK: Ações

    private func select(_ pin: MapPin) {
        model.selectedMerchant = pin.merchant
        // Centraliza um pouco ao sul do pino para ele ficar visível acima da folha de detalhe.
        var center = pin.coordinate
        center.latitude -= 0.003
        withAnimation(.easeInOut(duration: 0.4)) {
            position = .region(Self.region(around: center, span: 0.012))
        }
    }

    /// Fecha o detalhe e só então abre o login (duas folhas não podem coexistir).
    private func requestLogin() {
        model.selectedMerchant = nil
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            environment.isPresentingLogin = true
        }
    }

    /// Como o web: se a pessoa está em Itacaré, o mapa vai para onde ela está. De longe, fica em Itacaré.
    private func centerOnUserIfNearby(_ location: CLLocation?) {
        guard !didCenterOnUser, let location else { return }
        didCenterOnUser = true
        let center = CLLocation(latitude: AppConfig.itacareCenter.latitude, longitude: AppConfig.itacareCenter.longitude)
        guard location.distance(from: center) < 20_000 else { return }
        withAnimation(.easeInOut(duration: 0.5)) {
            position = .region(Self.region(around: location.coordinate, span: 0.02))
        }
    }

    private func distanceText(for merchant: Merchant) -> String? {
        merchant.distance(from: environment.location.location).map { DistanceFormatter.text(meters: $0) }
    }

    private static func region(around center: CLLocationCoordinate2D, span: Double) -> MKCoordinateRegion {
        MKCoordinateRegion(center: center, span: MKCoordinateSpan(latitudeDelta: span, longitudeDelta: span))
    }
}
