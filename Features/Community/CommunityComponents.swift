import PhotosUI
import SwiftUI

/// Quem o usuário está prestes a bloquear.
struct BlockCandidate: Equatable {
    let id: String
    let name: String
}

/// Diálogos de "Denunciar" (motivos) e "Bloquear" + aviso de resultado, iguais em todas as seções.
private struct ModerationDialogs: ViewModifier {
    @Binding var reportTarget: ReportTarget?
    @Binding var blockCandidate: BlockCandidate?
    let moderation: CommunityModeration
    let userID: String?

    func body(content: Content) -> some View {
        content
            .confirmationDialog("Denunciar", isPresented: Binding(get: { reportTarget != nil }, set: { if !$0 { reportTarget = nil } }),
                                titleVisibility: .visible) {
                ForEach(ReportReason.allCases) { reason in
                    Button(reason.rawValue) {
                        if let target = reportTarget { Task { await moderation.report(target, reason: reason, userID: userID) } }
                        reportTarget = nil
                    }
                }
                Button("Cancelar", role: .cancel) { reportTarget = nil }
            } message: {
                Text("Por que você está denunciando? Nossa equipe vai analisar.")
            }
            .alert("Bloquear \(blockCandidate?.name ?? "usuário")?",
                   isPresented: Binding(get: { blockCandidate != nil }, set: { if !$0 { blockCandidate = nil } })) {
                Button("Bloquear", role: .destructive) {
                    if let candidate = blockCandidate { Task { await moderation.block(candidate.id, userID: userID) } }
                    blockCandidate = nil
                }
                Button("Cancelar", role: .cancel) { blockCandidate = nil }
            } message: {
                Text("Você não verá mais anúncios nem mensagens dessa pessoa.")
            }
            .alert("+iTA", isPresented: Binding(get: { moderation.notice != nil }, set: { if !$0 { moderation.notice = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(moderation.notice ?? "")
            }
    }
}

extension View {
    func moderationDialogs(report: Binding<ReportTarget?>, block: Binding<BlockCandidate?>,
                           moderation: CommunityModeration, userID: String?) -> some View {
        modifier(ModerationDialogs(reportTarget: report, blockCandidate: block, moderation: moderation, userID: userID))
    }

    /// Aviso simples de uma seção (erros e confirmações).
    func noticeAlert(_ notice: Binding<String?>) -> some View {
        alert("+iTA", isPresented: Binding(get: { notice.wrappedValue != nil }, set: { if !$0 { notice.wrappedValue = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(notice.wrappedValue ?? "")
        }
    }
}

/// Estados comuns de lista: carregando, erro e vazio.
struct ListStateView<Content: View>: View {
    let state: ListState
    let isEmpty: Bool
    let emptyTitle: String
    let emptyText: String
    let symbol: String
    var detail: String? = nil
    let retry: () -> Void
    @ViewBuilder var content: () -> Content

    var body: some View {
        switch state {
        case .idle, .loading:
            ProgressView().frame(maxWidth: .infinity, minHeight: 200)
        case .failed:
            ContentUnavailableView {
                Label("Sem conexão", systemImage: "wifi.exclamationmark")
            } description: {
                Text(detail.map { "Não foi possível carregar.\n\($0)" } ?? "Não foi possível carregar.")
            } actions: {
                Button("Tentar de novo", action: retry)
            }
        case .loaded where isEmpty:
            ContentUnavailableView(emptyTitle, systemImage: symbol, description: Text(emptyText))
        case .loaded:
            content()
        }
    }
}

/// Menu "⋯" de um anúncio: editar/excluir (dono) ou denunciar/bloquear (outros).
struct ListingMenu: View {
    let isOwner: Bool
    let onEdit: (() -> Void)?
    let onDelete: () -> Void
    let onReport: () -> Void
    let onBlock: () -> Void

    var body: some View {
        Menu {
            if isOwner {
                if let onEdit { Button(action: onEdit) { Label("Editar", systemImage: "pencil") } }
                Button(role: .destructive, action: onDelete) { Label("Excluir", systemImage: "trash") }
            } else {
                Button(action: onReport) { Label("Denunciar", systemImage: "exclamationmark.bubble") }
                Button(role: .destructive, action: onBlock) { Label("Bloquear usuário", systemImage: "hand.raised") }
            }
        } label: {
            Image(systemName: "ellipsis.circle").font(.title3).foregroundStyle(.secondary).frame(width: 44, height: 44)
        }
        .accessibilityLabel("Mais opções")
    }
}

/// Seleção de fotos para formulários: mostra as já salvas (removíveis) e as novas (JPEG já reduzido).
struct PhotoField: View {
    @Binding var existing: [String]
    @Binding var newPhotos: [Data]
    var limit = 6

    @State private var items: [PhotosPickerItem] = []

    private var count: Int { existing.count + newPhotos.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if count > 0 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(existing.enumerated()), id: \.offset) { index, url in
                            thumbnail { RemoteImage(urlString: url) { Color(.tertiarySystemFill) } } remove: { existing.remove(at: index) }
                        }
                        ForEach(Array(newPhotos.enumerated()), id: \.offset) { index, data in
                            thumbnail {
                                if let image = UIImage(data: data) { Image(uiImage: image).resizable().scaledToFill() } else { Color(.tertiarySystemFill) }
                            } remove: { newPhotos.remove(at: index) }
                        }
                    }
                }
            }
            if count < limit {
                PhotosPicker(selection: $items, maxSelectionCount: limit - count, matching: .images) {
                    Label(count == 0 ? "Adicionar fotos" : "Adicionar mais fotos", systemImage: "photo.badge.plus")
                }
            }
        }
        .onChange(of: items) { _, picked in
            guard !picked.isEmpty else { return }
            Task {
                for item in picked {
                    if let data = try? await item.loadTransferable(type: Data.self), let jpeg = AvatarImage.jpeg(from: data), count < limit {
                        newPhotos.append(jpeg)
                    }
                }
                items = []
            }
        }
    }

    private func thumbnail<Photo: View>(@ViewBuilder _ image: () -> Photo, remove: @escaping () -> Void) -> some View {
        image()
            .frame(width: 84, height: 84)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(alignment: .topTrailing) {
                Button(action: remove) {
                    Image(systemName: "xmark.circle.fill").symbolRenderingMode(.palette).foregroundStyle(.white, .black.opacity(0.6))
                }
                .padding(4)
                .accessibilityLabel("Remover foto")
            }
    }
}

/// Foto de capa de um card (ou degradê com ícone quando não há foto).
struct CoverImage: View {
    let urlString: String?
    let symbol: String
    var height: CGFloat = 150

    var body: some View {
        RemoteImage(urlString: urlString) {
            LinearGradient(colors: [Color(hex: 0x123A5C), Color(hex: 0x0B1B2E)], startPoint: .topLeading, endPoint: .bottomTrailing)
                .overlay(Image(systemName: symbol).font(.system(size: 36)).foregroundStyle(.white.opacity(0.25)))
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .clipped()
    }
}

/// Cabeçalho de seção com botão de criar.
struct SectionTitleBar: View {
    let title: String
    let subtitle: String
    let actionTitle: String
    let action: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.play(.title3, bold: true))
                Text(subtitle).font(.play(.footnote)).foregroundStyle(.secondary)
            }
            Spacer()
            Button(action: action) { Label(actionTitle, systemImage: "plus") }
                .font(.play(.footnote, bold: true))
                .buttonStyle(.borderedProminent)
                .tint(Color.brand)
        }
    }
}
