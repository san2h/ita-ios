#if DEBUG
import SwiftUI

/// Dados fictícios só para os prints do CI.
struct SampleNotificationRepository: NotificationRepository {
    static let now = Date(timeIntervalSince1970: 1_785_000_000)

    func fetch(userID: String, isAdmin: Bool, now: Date) async -> NotificationFetch {
        let t = now
        return NotificationFetch(items: [
            AppNotification(id: "a1", kind: .sosAlert, date: t.addingTimeInterval(-120), title: "EMERGÊNCIA S.O.S!", message: "Marina precisa de ajuda agora.", senderID: "u1"),
            AppNotification(id: "a2", kind: .serviceChat, date: t.addingTimeInterval(-900), title: "Orçamento: Carlos", message: "Consigo fazer o serviço amanhã de manhã, pode ser?", senderID: "u2"),
            AppNotification(id: "a3", kind: .friendRequest, date: t.addingTimeInterval(-3600), title: "Pedido de amizade", message: "Julia quer ser sua amiga.", senderID: "u3"),
            AppNotification(id: "a4", kind: .promo, date: t.addingTimeInterval(-7200), title: "Promoção / Aviso", message: "Bar do Rio: Cerveja dobrada até as 19h"),
            AppNotification(id: "a5", kind: .rideChat, date: t.addingTimeInterval(-86400), title: "Carona: Pedro", message: "Saio às 8h da praça, tem lugar.", senderID: "u4")
        ])
    }
}

struct NotificationsDebugHost: View {
    let showPanel: Bool
    @State private var model = NotificationsViewModel(repository: SampleNotificationRepository(), state: InMemoryNotificationState())

    var body: some View {
        NavigationStack {
            List { Text("Início") }
                .navigationTitle("+iTACARÉ")
                .toolbar { ToolbarItem(placement: .topBarTrailing) { NotificationBellButton(model: model) } }
        }
        .task {
            await model.refresh(userID: "sample", isAdmin: false)
            if showPanel { model.openPanel() }
        }
        .sheet(isPresented: .constant(showPanel)) { NotificationsSheet(model: model) }
    }
}
#endif
