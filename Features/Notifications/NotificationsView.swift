import SwiftUI

/// Sininho do topo direito (igual ao TopBar do Android/web): contador vermelho e painel com os avisos.
struct NotificationBellButton: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var isOpen = false
    var injected: NotificationsViewModel?

    init(model: NotificationsViewModel? = nil) { injected = model }

    var body: some View {
        let model = injected ?? environment.notifications
        Button {
            model.openPanel()
            isOpen = true
        } label: {
            Image(systemName: model.unreadCount > 0 ? "bell.badge.fill" : "bell.fill")
                .symbolRenderingMode(.palette)
                .foregroundStyle(model.unreadCount > 0 ? Color.red : Color.primary, Color.primary)
                .overlay(alignment: .topTrailing) {
                    if let text = NotificationRules.badgeText(model.unreadCount) {
                        Text(text)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 4)
                            .frame(minWidth: 16, minHeight: 16)
                            .background(Color.red, in: Capsule())
                            .offset(x: 10, y: -8)
                    }
                }
        }
        .accessibilityLabel("Notificações")
        .accessibilityValue(model.unreadCount > 0 ? "\(model.unreadCount) novas" : "nenhuma nova")
        .sheet(isPresented: $isOpen, onDismiss: { model.closePanel() }) {
            NotificationsSheet(model: model)
        }
    }
}

struct NotificationsSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss
    let model: NotificationsViewModel

    var body: some View {
        NavigationStack {
            List {
                if !model.failedSources.isEmpty {
                    Label("Não consegui carregar: \(model.failedSources.joined(separator: ", ")).", systemImage: "wifi.exclamationmark")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
                ForEach(model.items) { item in
                    Button { open(item) } label: { row(item) }
                        .buttonStyle(.plain)
                        .swipeActions {
                            Button(role: .destructive) { model.dismiss(item.id) } label: { Label("Dispensar", systemImage: "trash") }
                        }
                }
            }
            .listStyle(.plain)
            .overlay {
                if model.items.isEmpty {
                    if model.isLoading && !model.hasLoaded {
                        ProgressView()
                    } else {
                        ContentUnavailableView("Tudo em dia", systemImage: "bell.slash",
                                               description: Text("Você não tem avisos no momento."))
                    }
                }
            }
            .navigationTitle("Notificações")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !model.items.isEmpty { Button("Limpar tudo") { model.dismissAll() } }
                }
                ToolbarItem(placement: .topBarTrailing) { Button("Fechar") { dismiss() } }
            }
            .refreshable { await environment.refreshNotifications() }
        }
        .presentationDetents([.medium, .large])
    }

    private func row(_ item: AppNotification) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: item.kind.symbol)
                .font(.title3)
                .foregroundStyle(item.kind.isEmergency ? Color.red : Color.accentColor)
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(item.title).font(.subheadline.weight(.semibold)).foregroundStyle(item.kind.isEmergency ? Color.red : Color.primary)
                    if model.highlightedIDs.contains(item.id) {
                        Circle().fill(Color.blue).frame(width: 8, height: 8).accessibilityLabel("Nova")
                    }
                }
                Text(item.message).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                if let date = item.date {
                    Text(date, format: .relative(presentation: .named)).font(.caption2).foregroundStyle(.tertiary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    private func open(_ item: AppNotification) {
        dismiss()
        environment.open(item.kind.destination)
    }
}
