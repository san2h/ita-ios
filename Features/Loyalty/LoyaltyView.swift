import SwiftUI

/// Fidelidade (cliente): QR para o caixa, cartões de selos por comércio e avisos.
struct LoyaltyView: View {
    @Environment(AppEnvironment.self) private var environment
    @Bindable var model: LoyaltyViewModel
    @State private var tab = Tab.cards
    @State private var scanning = false
    @State private var expanded: String?
    @State private var leaving: LoyaltyCard?

    enum Tab: Hashable { case cards, notices }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    customerCode
                    Button { environment.location.startPrecise(); scanning = true } label: {
                        Label("Ler QR do comércio", systemImage: "qrcode.viewfinder").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.brandPrimary)
                    .disabled(model.isJoining)
                    Picker("Mostrar", selection: $tab) {
                        Text("Meus cartões").tag(Tab.cards)
                        Text(model.unread > 0 ? "Avisos (\(model.unread))" : "Avisos").tag(Tab.notices)
                    }
                    .pickerStyle(.segmented)
                    if tab == .cards { cardList } else { noticeList }
                }
                .padding(16)
            }
            .nightBackground()
            .navigationTitle("Fidelidade")
            .navigationBarTitleDisplayMode(.inline)
            .refreshable { await model.load() }
        }
        .task { await model.load() }
        .task { await keepCodeFresh() }
        .onChange(of: tab) { _, value in if value == .notices { Task { await model.markNoticesRead() } } }
        .fullScreenCover(isPresented: $scanning) {
            FriendQRScannerSheet(onScan: { value in
                scanning = false
                Task { await model.join(qr: value, location: environment.location.location) }
            }, hint: "Aponte para o QR de fidelidade no balcão.")
        }
        .onDisappear { environment.location.stopPrecise() }
        .alert(model.visit?.title ?? "", isPresented: Binding(get: { model.visit != nil }, set: { if !$0 { model.visit = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(model.visit?.message ?? "") }
        .confirmationDialog("Sair do programa de \(leaving?.merchantName ?? "")?",
                            isPresented: Binding(get: { leaving != nil }, set: { if !$0 { leaving = nil } }), titleVisibility: .visible, presenting: leaving) { card in
            Button("Sair do programa", role: .destructive) { Task { await model.leave(card) } }
        } message: { _ in Text("Seu cartão e o histórico de visitas nele serão apagados. O XP que você já ganhou fica.") }
        .noticeAlert($model.notice)
    }

    /// O código vale 2 minutos; troca sozinho enquanto a tela está aberta.
    private func keepCodeFresh() async {
        while !Task.isCancelled {
            await model.renewCode()
            let wait = model.code.map { max(5, $0.expiresAt.timeIntervalSinceNow) } ?? 15
            try? await Task.sleep(for: .seconds(wait))
        }
    }

    private var customerCode: some View {
        VStack(spacing: 8) {
            Text("Meu QR de fidelidade").font(.play(.headline, bold: true))
            if let code = model.code {
                QRCodeView(text: code.qrText, size: 176, label: "Meu QR de fidelidade")
                Text("Mostre ao caixa para registrar sua visita.").font(.play(.footnote))
                HStack(spacing: 4) {
                    Text("Vale por")
                    Text(timerInterval: Date()...max(Date(), code.expiresAt), countsDown: true).monospacedDigit()
                    Text("e uma só leitura.")
                }
                .font(.play(.caption)).foregroundStyle(.secondary)
            } else if let error = model.codeError {
                Text(error).font(.play(.footnote)).foregroundStyle(.red)
                Button("Tentar de novo") { Task { await model.renewCode() } }.font(.play(.footnote, bold: true))
            } else {
                ProgressView().frame(height: 176)
            }
        }
        .frame(maxWidth: .infinity)
        .cardStyle()
    }

    private var cardList: some View {
        ListStateView(state: model.state, isEmpty: model.cards.isEmpty, emptyTitle: "Você ainda não está em nenhum programa",
                      emptyText: "Leia o QR de fidelidade no balcão de um comércio para ganhar seu cartão de selos.", symbol: "giftcard",
                      retry: { Task { await model.load() } }) {
            VStack(spacing: 12) { ForEach(model.cards) { card in cardRow(card) } }
        }
    }

    private func cardRow(_ card: LoyaltyCard) -> some View {
        let isOpen = expanded == card.id
        return VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation { expanded = isOpen ? nil : card.id }
                if !isOpen { Task { await model.loadPromotions(card) } }
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(card.merchantName).font(.play(.headline, bold: true))
                        Text("\(card.stamps) de \(card.goal) selos · \(card.level.emoji) \(card.level.title)\(card.isActive ? "" : " · pausado")")
                            .font(.play(.footnote)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if card.isFull { Label("Brinde", systemImage: "gift.fill").font(.play(.caption, bold: true)).foregroundStyle(Color.partnerGold) }
                    Image(systemName: isOpen ? "chevron.up" : "chevron.down").foregroundStyle(.secondary).accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(isOpen ? "Recolher" : "Ver detalhes")
            StampGrid(stamps: card.stamps, goal: card.goal)
            Text(card.isFull ? "Cartão cheio! Mostre ao caixa para pegar: \(card.reward)" : "Brinde no cartão cheio: \(card.reward)")
                .font(.play(.footnote, bold: card.isFull)).foregroundStyle(card.isFull ? Color.partnerGold : Color.primary)
            if isOpen { details(card) }
        }
        .cardStyle()
    }

    @ViewBuilder private func details(_ card: LoyaltyCard) -> some View {
        Divider()
        Text("\(card.visits) visita\(card.visits == 1 ? "" : "s") · \(card.redeemed) brinde\(card.redeemed == 1 ? "" : "s") resgatado\(card.redeemed == 1 ? "" : "s")")
            .font(.play(.footnote)).foregroundStyle(.secondary)
        if let next = card.nextLevel, let left = card.visitsToNextLevel, left > 0 {
            Text("Falta\(left == 1 ? "" : "m") \(left) visita\(left == 1 ? "" : "s") para o nível \(next.title).").font(.play(.footnote))
        }
        if let benefit = card.levelBenefit, !benefit.isEmpty { Text("Seu benefício: \(benefit)").font(.play(.footnote, bold: true)) }
        Text("Promoções para você").font(.play(.subheadline, bold: true))
        if let promotions = model.promotions[card.id] {
            if promotions.isEmpty { Text("Nenhuma promoção no momento.").font(.play(.footnote)).foregroundStyle(.secondary) }
            ForEach(promotions) { promo in
                VStack(alignment: .leading, spacing: 2) {
                    Text(promo.title).font(.play(.subheadline, bold: true))
                    if let details = promo.details { Text(details).font(.play(.footnote)) }
                    Text(promo.validUntil.map { "até \($0.formatted(date: .numeric, time: .omitted))" } ?? "sem data para acabar")
                        .font(.play(.caption)).foregroundStyle(.secondary)
                }
            }
        } else { ProgressView() }
        Button("Sair deste programa", role: .destructive) { leaving = card }.font(.play(.footnote))
    }

    @ViewBuilder private var noticeList: some View {
        if model.notices.isEmpty {
            ContentUnavailableView("Nenhum aviso por enquanto", systemImage: "bell")
        } else {
            VStack(spacing: 12) {
                ForEach(model.notices) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.merchantName).font(.play(.caption, bold: true)).foregroundStyle(Color.brand)
                        Text(item.title).font(.play(.headline, bold: true))
                        Text(item.message).font(.play(.subheadline))
                        if let date = item.date { Text(date.formatted(date: .abbreviated, time: .shortened)).font(.play(.caption)).foregroundStyle(.secondary) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cardStyle()
                }
            }
        }
    }
}

/// Uma bolinha por visita; a última é o brinde.
private struct StampGrid: View {
    let stamps: Int
    let goal: Int

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 34), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(0..<goal, id: \.self) { index in
                Image(systemName: index == goal - 1 ? "gift.fill" : (index < stamps ? "checkmark" : "circle.dotted"))
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(index < stamps ? Color.white : Color.secondary)
                    .frame(width: 34, height: 34)
                    .background(index < stamps ? Color.brand : Color(.tertiarySystemFill), in: Circle())
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(stamps) de \(goal) selos")
    }
}
