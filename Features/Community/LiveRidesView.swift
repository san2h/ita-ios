import MapKit
import SwiftUI

/// Mapa ao vivo: motorista inicia o trajeto, passageiro pede carona; avisos a 150/50/40/30/20 m e "chegou" a 10 m.
struct LiveRidesView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss
    let model: LiveRidesViewModel

    @State private var camera: MapCameraPosition = .region(MKCoordinateRegion(
        center: AppConfig.itacareCenter, span: MKCoordinateSpan(latitudeDelta: 0.03, longitudeDelta: 0.03)))
    @State private var showConsent = false
    @State private var pending: LiveMode?

    private var userID: String? { environment.session.userID?.uuidString.lowercased() }
    private var location: LocationService { environment.location }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                map
                VStack(spacing: 10) {
                    if let banner = model.banner { bannerView(banner).padding(.top, 44) }
                    Spacer()
                    if let xp = model.xpEarned { xpView(xp) }
                    controls
                }
                .padding(16)
            }
            .navigationTitle("Mapa ao vivo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fechar") { dismiss() } } }
        }
        .task {
            location.startPrecise()
            if let userID { await model.watch(userID: userID) }
        }
        .onChange(of: location.location) { _, new in
            guard let new else { return }
            let coordinate = new.coordinate
            if model.isActive { camera = .region(MKCoordinateRegion(center: coordinate, span: MKCoordinateSpan(latitudeDelta: 0.004, longitudeDelta: 0.004))) }
            Task { await model.locationUpdated(coordinate) }
        }
        .onDisappear {
            location.stopPrecise()
            Task { await model.close() }
        }
        .sheet(isPresented: $showConsent) {
            LiveRidesConsentView(onAccept: {
                model.acceptConsent()
                showConsent = false
                if let pending { toggle(pending) }
                pending = nil
            }, onCancel: { showConsent = false; pending = nil })
            .presentationDetents([.medium, .large])
        }
    }

    private var map: some View {
        Map(position: $camera) {
            if let mine = model.myCoordinate, let mode = model.mode {
                Annotation("Você", coordinate: mine) { marker(for: mode, isMe: true) }
            }
            ForEach(model.others) { person in
                Annotation(person.name, coordinate: person.coordinate) { marker(for: person.type, isMe: false) }
            }
        }
        .mapControls { MapCompass() }
        .ignoresSafeArea(edges: .bottom)
        .overlay(alignment: .topLeading) { statusChip.padding(12) }
    }

    private var statusChip: some View {
        Label(chipText, systemImage: model.isActive ? "location.fill" : "location.slash")
            .font(.play(.caption, bold: true))
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(.ultraThinMaterial, in: Capsule())
    }

    private var chipText: String {
        if !location.isAuthorized && location.authorization != .notDetermined { return "Sem permissão de localização" }
        if let mode = model.mode { return model.myCoordinate == nil ? "Aguardando GPS…" : "Compartilhando como \(mode.title.lowercased())" }
        return "Você não está compartilhando"
    }

    private func marker(for mode: LiveMode, isMe: Bool) -> some View {
        Image(systemName: mode == .driver ? "car.fill" : "hand.thumbsup.fill")
            .font(.system(size: isMe ? 18 : 15, weight: .bold))
            .foregroundStyle(.white)
            .padding(isMe ? 10 : 8)
            .background(mode == .driver ? Color.brandSecondary : Color.orange, in: Circle())
            .overlay(Circle().stroke(.white, lineWidth: 2))
            .shadow(radius: 3)
            .accessibilityLabel(isMe ? "Você" : mode.title)
    }

    private var controls: some View {
        VStack(spacing: 8) {
            if !location.isAuthorized && location.authorization != .notDetermined {
                Text("Ative a localização do +iTACARÉ nos Ajustes para usar o mapa ao vivo.")
                    .font(.play(.footnote)).multilineTextAlignment(.center)
                Button("Abrir Ajustes") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
            }
            HStack(spacing: 10) {
                modeButton(.driver, title: "Iniciar trajeto", subtitle: "Sou motorista", symbol: "car.fill", tint: .brandSecondary)
                modeButton(.passenger, title: "Pedir carona", subtitle: "Sou passageiro", symbol: "hand.thumbsup.fill", tint: .orange)
            }
            if model.isActive {
                Text("Sua posição some do mapa dos outros ao parar ou fechar esta tela.")
                    .font(.play(.caption2)).foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
    }

    private func modeButton(_ mode: LiveMode, title: String, subtitle: String, symbol: String, tint: Color) -> some View {
        let active = model.mode == mode
        return Button { toggle(mode) } label: {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.title3)
                Text(active ? "Parar" : title).font(.play(.footnote, bold: true))
                Text(active ? "Compartilhando" : subtitle).font(.play(.caption2))
            }
            .frame(maxWidth: .infinity).padding(.vertical, 10)
            .foregroundStyle(active ? .white : tint)
            .background(active ? tint : tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
        }
        .disabled(!location.isAuthorized && location.authorization != .notDetermined)
    }

    private func toggle(_ mode: LiveMode) {
        guard let userID else { return }
        if model.mode == mode {
            Task { await model.stopSharing() }
            return
        }
        guard model.hasConsented else { pending = mode; showConsent = true; return }
        location.startPrecise()
        Task { await model.start(mode: mode, userID: userID, name: environment.profile.displayName) }
    }

    private func bannerView(_ banner: LiveRidesViewModel.Banner) -> some View {
        Label(banner.message, systemImage: banner.isArrival ? "hand.thumbsup.fill" : "mappin.and.ellipse")
            .font(.play(.subheadline, bold: true))
            .padding(.horizontal, 16).padding(.vertical, 10)
            .foregroundStyle(banner.isArrival ? Color.black : .white)
            .background(banner.isArrival ? Color.green : Color.brandSecondary, in: Capsule())
            .shadow(radius: 4)
            .accessibilityAddTraits(.updatesFrequently)
    }

    private func xpView(_ amount: Int) -> some View {
        Label("+\(amount) XP", systemImage: "bolt.fill")
            .font(.play(.headline, bold: true))
            .padding(.horizontal, 16).padding(.vertical, 8)
            .background(Color.yellow, in: Capsule()).foregroundStyle(.black)
            .task { try? await Task.sleep(for: .seconds(2.5)); model.dismissXP() }
    }
}

private struct LiveRidesConsentView: View {
    let onAccept: () -> Void
    let onCancel: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Compartilhar sua posição ao vivo").font(.play(.title3, bold: true))
                    Text("Ao iniciar, sua posição exata, seu nome e se você é motorista ou passageiro ficam visíveis em tempo real para outras pessoas que estiverem com o mapa ao vivo aberto (inclusive no app web).")
                    Text("Motoristas só veem passageiros e passageiros só veem motoristas. A posição só é usada com esta tela aberta e deixa de ser compartilhada quando você para ou sai da tela.")
                    Text("Combine a carona pelo chat e só encontre pessoas em locais públicos. Você pode denunciar ou bloquear qualquer usuário; bloqueados não aparecem no seu mapa.")
                }
                .font(.play(.body)).padding(20)
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    Button("Concordo e quero compartilhar", action: onAccept).buttonStyle(.brandPrimary)
                    Button("Agora não", action: onCancel)
                }
                .padding(16).background(Color.surface)
            }
        }
    }
}
