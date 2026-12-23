import SwiftUI

enum PasswordRules {
    static let minLength = 6

    static func error(current: String, new: String, repeated: String, needsCurrent: Bool) -> String? {
        if needsCurrent && current.isEmpty { return "Digite a senha atual." }
        if new.count < minLength { return "A nova senha precisa ter pelo menos \(minLength) caracteres." }
        if new != repeated { return "A confirmação não é igual à nova senha." }
        return nil
    }
}

/// Troca de senha dentro do app (igual a "Conta e privacidade" do Android).
struct ChangePasswordSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss
    @State private var current = ""
    @State private var new = ""
    @State private var repeated = ""
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var done = false

    var body: some View {
        let needsCurrent = environment.auth.hasPassword
        NavigationStack {
            Form {
                Section {
                    if needsCurrent {
                        SecureField("Senha atual", text: $current).textContentType(.password)
                    }
                    SecureField("Nova senha", text: $new).textContentType(.newPassword)
                    SecureField("Repita a nova senha", text: $repeated).textContentType(.newPassword)
                } footer: {
                    Text(needsCurrent ? "Mínimo de \(PasswordRules.minLength) caracteres."
                         : "Você entrou sem senha. Crie uma para também poder entrar com e-mail.")
                }
                if let errorMessage { Section { Text(errorMessage).foregroundStyle(.red).font(.play(.footnote)) } }
                Section {
                    Button { Task { await save(needsCurrent: needsCurrent) } } label: {
                        Group { if isSaving { ProgressView() } else { Text("Salvar senha") } }.frame(maxWidth: .infinity)
                    }
                    .disabled(isSaving)
                }
            }
            .navigationTitle(needsCurrent ? "Mudar senha" : "Criar senha")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } } }
            .alert("Senha alterada", isPresented: $done) { Button("OK") { dismiss() } }
        }
    }

    private func save(needsCurrent: Bool) async {
        errorMessage = PasswordRules.error(current: current, new: new, repeated: repeated, needsCurrent: needsCurrent)
        guard errorMessage == nil else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await environment.auth.changePassword(current: needsCurrent ? current : nil, new: new)
            done = true
        } catch PasswordChangeError.wrongCurrent {
            errorMessage = "A senha atual está incorreta."
        } catch {
            errorMessage = "Não foi possível trocar a senha. Tente de novo."
        }
    }
}
