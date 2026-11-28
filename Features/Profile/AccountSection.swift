import SwiftUI

/// "Conta e privacidade": usuários bloqueados, páginas legais, suporte e exclusão da conta (App Store 1.2, 5.1.1).
struct AccountSection: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.openURL) private var openURL
    @State private var showBlocked = false
    @State private var showDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Conta e privacidade").font(.play(.headline, bold: true)).padding(.bottom, 8)
            row("Usuários bloqueados", symbol: "hand.raised") { showBlocked = true }
            Divider()
            row("Política de privacidade", symbol: "lock.shield") { openURL(AppConfig.privacyURL) }
            Divider()
            row("Termos de uso", symbol: "doc.text") { openURL(AppConfig.termsURL) }
            Divider()
            row("Suporte e contato", symbol: "questionmark.circle") { openURL(AppConfig.supportURL) }
            Divider()
            row("Excluir minha conta", symbol: "trash", tint: .red) { showDelete = true }
        }
        .cardStyle()
        .sheet(isPresented: $showBlocked) { BlockedUsersSheet() }
        .sheet(isPresented: $showDelete) { DeleteAccountSheet() }
    }

    private func row(_ title: String, symbol: String, tint: Color = .primary, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol).frame(width: 24)
                Text(title).font(.play(.body))
                Spacer()
                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
            }
            .foregroundStyle(tint)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

@MainActor
@Observable
final class BlockedUsersViewModel {
    private(set) var names: [String: String] = [:]
    private(set) var isLoading = true
    let moderation: CommunityModeration
    private let lookup: ProfileNaming

    init(moderation: CommunityModeration, lookup: ProfileNaming) {
        self.moderation = moderation; self.lookup = lookup
    }

    var ids: [String] { moderation.blocked.sorted() }

    func load(userID: String?) async {
        await moderation.load(userID: userID)
        names = await lookup.names(for: ids)
        isLoading = false
    }

    func displayName(_ id: String) -> String { names[id] ?? "Usuário \(id.prefix(6))" }

    func unblock(_ id: String, userID: String?) async {
        await moderation.unblock(id, userID: userID)
    }
}

struct BlockedUsersSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss
    @State private var model: BlockedUsersViewModel?

    private var userID: String? { environment.session.userID?.uuidString.lowercased() }

    var body: some View {
        NavigationStack {
            Group {
                if let model {
                    if model.isLoading {
                        ProgressView()
                    } else if model.ids.isEmpty {
                        ContentUnavailableView("Ninguém bloqueado", systemImage: "hand.raised",
                                               description: Text("Quem você bloquear aparece aqui, e você pode desbloquear quando quiser."))
                    } else {
                        List(model.ids, id: \.self) { id in
                            HStack {
                                Text(model.displayName(id)).font(.play(.body))
                                Spacer()
                                Button("Desbloquear") { Task { await model.unblock(id, userID: userID) } }
                                    .buttonStyle(.bordered)
                            }
                        }
                    }
                } else {
                    ProgressView()
                }
            }
            .navigationTitle("Usuários bloqueados")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fechar") { dismiss() } } }
        }
        .task {
            let model = BlockedUsersViewModel(moderation: environment.community.moderation,
                                              lookup: SupabaseProfileNames(client: environment.supabase))
            self.model = model
            await model.load(userID: userID)
        }
        .noticeAlert(Binding(get: { environment.community.moderation.notice }, set: { environment.community.moderation.notice = $0 }))
    }
}

/// Exclusão definitiva: o usuário precisa digitar EXCLUIR.
struct DeleteAccountSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss
    @State private var confirmation = ""
    @State private var isDeleting = false
    @State private var errorMessage: String?

    static let keyword = "EXCLUIR"
    private var canDelete: Bool { confirmation.trimmingCharacters(in: .whitespaces).uppercased() == Self.keyword && !isDeleting }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Isto apaga sua conta e seus dados do +iTACARÉ: perfil, XP, Itacoins, mensagens, anúncios, clubes e conexões. Não dá para desfazer.")
                        .font(.play(.body))
                }
                Section("Digite \(Self.keyword) para confirmar") {
                    TextField(Self.keyword, text: $confirmation)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                }
                if let errorMessage {
                    Section { Text(errorMessage).foregroundStyle(.red).font(.play(.footnote)) }
                }
                Section {
                    Button(role: .destructive) { Task { await delete() } } label: {
                        Group { if isDeleting { ProgressView() } else { Text("Excluir conta definitivamente") } }
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(!canDelete)
                }
            }
            .navigationTitle("Excluir conta")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } } }
            .interactiveDismissDisabled(isDeleting)
        }
    }

    private func delete() async {
        isDeleting = true
        defer { isDeleting = false }
        do {
            try await environment.auth.deleteAccount()
            dismiss()
        } catch {
            errorMessage = "Não foi possível excluir agora. Tente de novo ou escreva para \(AppConfig.supportEmail)."
        }
    }
}
