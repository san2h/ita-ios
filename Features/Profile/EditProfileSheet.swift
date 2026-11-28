import SwiftUI

/// Edição do perfil (nickname, bio e redes). A foto é trocada tocando no avatar.
struct EditProfileSheet: View {
    @Environment(\.dismiss) private var dismiss
    let model: ProfileViewModel
    @State private var draft: ProfileEdits

    init(model: ProfileViewModel) {
        self.model = model
        _draft = State(initialValue: model.edits())
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Detalhes do documento") {
                    TextField("Nickname (nome na vila)", text: $draft.fullName)
                        .textInputAutocapitalization(.words)
                    TextField("Sobre mim", text: $draft.bio, axis: .vertical)
                        .lineLimit(3...6)
                }
                Section("Redes sociais") {
                    field("Instagram", "@usuario", $draft.instagram)
                    field("Facebook", "link ou usuário", $draft.facebook)
                    field("X (Twitter)", "@usuario", $draft.xLink)
                    field("Threads", "@usuario", $draft.threads)
                    field("LinkedIn", "link do perfil", $draft.linkedin)
                    field("Chess.com", "usuário", $draft.chessUsername)
                }
            }
            .navigationTitle("Editar perfil")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { if await model.save(draft) { dismiss() } }
                    } label: {
                        if model.isSaving { ProgressView() } else { Text("Salvar").bold() }
                    }
                    .disabled(!draft.isValid || model.isSaving)
                }
            }
        }
    }

    private func field(_ title: String, _ prompt: String, _ text: Binding<String>) -> some View {
        LabeledContent(title) {
            TextField(prompt, text: text)
                .multilineTextAlignment(.trailing)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
    }
}

/// Extrato de Itacoins (últimas 20 transações, como no web).
struct ItacoinHistorySheet: View {
    @Environment(\.dismiss) private var dismiss
    let transactions: [ItacoinTransaction]
    let balance: Int

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Saldo atual") {
                        Text("\(balance) Itacoins").font(.play(.body, bold: true))
                    }
                }
                Section("Últimas transações") {
                    ForEach(transactions) { transaction in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(transaction.description ?? "Transação").font(.play(.body))
                                if let date = transaction.createdAt {
                                    Text(date, format: .dateTime.day().month().hour().minute())
                                        .font(.play(.caption)).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Text(transaction.isCredit ? "+\(transaction.amount)" : "\(transaction.amount)")
                                .font(.play(.body, bold: true))
                                .foregroundStyle(transaction.isCredit ? Color.brand : Color.red)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .navigationTitle("Extrato")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fechar") { dismiss() } } }
        }
    }
}
