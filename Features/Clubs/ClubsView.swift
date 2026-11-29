import SwiftUI

/// Sub-aba Clubes do +iTA: lista de clubes abertos e pagos; tocar abre o clube.
/// Usa a `NavigationStack` do PremiumView (não cria outra).
struct ClubsView: View {
    @Environment(AppEnvironment.self) private var environment
    let model: ClubsViewModel

    private var userID: String? { environment.session.userID?.uuidString.lowercased() }

    var body: some View {
        Group {
            switch model.state {
            case .idle, .loading:
                ProgressView().frame(maxWidth: .infinity, minHeight: 200)
            case .failed:
                ContentUnavailableView {
                    Label("Sem conexão", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(model.errorDetail.map { "Não foi possível carregar os clubes.\n\($0)" } ?? "Não foi possível carregar os clubes.")
                } actions: {
                    Button("Tentar de novo") { Task { await model.load(userID: userID) } }
                }
            case .loaded where model.clubs.isEmpty:
                ContentUnavailableView("Nenhum clube ainda", systemImage: "person.3",
                                       description: Text("Quando houver clubes ativos, eles aparecem aqui."))
            case .loaded:
                list
            }
        }
        .navigationDestination(for: Club.self) { club in
            if let userID {
                ClubDetailView(model: model.detail(for: club, userID: userID))
            }
        }
        .task { await model.load(userID: userID) }
        .refreshable { await model.load(userID: userID) }
    }

    private var list: some View {
        ScrollView {
            LazyVStack(spacing: 14) {
                ForEach(model.sortedClubs) { club in
                    NavigationLink(value: club) { ClubCard(club: club, isMember: model.isMember(club)) }
                        .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }
}

struct ClubCard: View {
    let club: Club
    let isMember: Bool

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            RemoteImage(urlString: club.imageURL) {
                LinearGradient(colors: [Color(hex: 0x123A5C), Color(hex: 0x0B1B2E)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .overlay(Image(systemName: "person.3.fill").font(.system(size: 40)).foregroundStyle(.white.opacity(0.25)))
            }
            .frame(height: 150)
            .frame(maxWidth: .infinity)
            .clipped()

            LinearGradient(colors: [.clear, .black.opacity(0.78)], startPoint: .center, endPoint: .bottom)

            VStack(alignment: .leading, spacing: 3) {
                Text(club.name).font(.play(.headline, bold: true)).lineLimit(1)
                Text(club.description ?? "Comunidade exclusiva").font(.play(.caption)).opacity(0.85).lineLimit(1)
            }
            .foregroundStyle(.white)
            .padding(14)

            VStack {
                HStack(spacing: 6) {
                    Text(club.category).font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(.ultraThinMaterial, in: Capsule())
                    Spacer()
                    if isMember {
                        Label("Membro", systemImage: "checkmark.circle.fill").font(.system(size: 10, weight: .bold))
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(Color.brand, in: Capsule()).foregroundStyle(.white)
                    }
                    Text(club.priceText).font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(club.isPaid ? Color.partnerGold : Color.green, in: Capsule())
                        .foregroundStyle(Color(hex: 0x050B14))
                }
                Spacer()
            }
            .padding(10)
        }
        .frame(height: 150)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(club.name), \(club.category), \(club.priceText)\(isMember ? ", você é membro" : "")")
    }
}
