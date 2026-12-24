import SwiftUI

/// Botão principal da marca (verde, largura total).
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.play(.headline))
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: 54)
            .foregroundStyle(.white)
            .background(Color.brand, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.5)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// Botão secundário: mesma forma do principal, com fundo verde translúcido (ex.: "Rota").
struct TintedButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.play(.headline))
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(Color.brand)
            .background(Color.brand.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.45)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var brandPrimary: PrimaryButtonStyle { PrimaryButtonStyle() }
}

extension ButtonStyle where Self == TintedButtonStyle {
    static var brandTinted: TintedButtonStyle { TintedButtonStyle() }
}

/// Cores de formulário que acompanham a tela: clara (login, creme) ou escura (cadastro, sobre foto).
struct FormPalette {
    let scheme: ColorScheme
    private var isLight: Bool { scheme == .light }

    var field: Color { isLight ? .white : .white.opacity(0.10) }
    var line: Color { isLight ? Color(hex: 0xE2E8F0) : .white.opacity(0.20) }
    var text: Color { isLight ? Color(hex: 0x1E293B) : .white }
    var support: Color { isLight ? Color(hex: 0x64748B) : Color(hex: 0xD1D5DB) }
    var placeholder: Color { isLight ? Color(hex: 0x7C8BA1) : Color(hex: 0xAEB6C2) }
    /// Verde dos links, escurecido no fundo claro para dar leitura.
    var link: Color { isLight ? Color(hex: 0x047857) : Color(hex: 0x34D399) }
}

/// Campo de formulário com ícone, no estilo dos cartões de login.
struct IconField<Field: View>: View {
    @Environment(\.colorScheme) private var scheme
    let icon: String
    @ViewBuilder var field: () -> Field

    var body: some View {
        let palette = FormPalette(scheme: scheme)
        HStack(spacing: 11) {
            AppIcon(icon, size: 21).foregroundStyle(Color(hex: 0x9CA3AF))
            field().font(.play(.body)).foregroundStyle(palette.text)
        }
        .padding(.horizontal, 15)
        .frame(minHeight: 56)
        .background(palette.field, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(palette.line))
    }
}

/// Senha com o olho para mostrar ou esconder.
struct PasswordField: View {
    @Environment(\.colorScheme) private var scheme
    let placeholder: String
    @Binding var text: String
    var contentType: UITextContentType = .password
    var onSubmit: () -> Void = {}
    @State private var isVisible = false

    var body: some View {
        IconField(icon: "lock") {
            HStack(spacing: 4) {
                Group {
                    if isVisible {
                        TextField("", text: $text, prompt: prompt).textInputAutocapitalization(.never).autocorrectionDisabled()
                    } else {
                        SecureField("", text: $text, prompt: prompt)
                    }
                }
                .textContentType(contentType)
                .submitLabel(.go)
                .onSubmit(onSubmit)
                .accessibilityLabel(placeholder)
                Button { isVisible.toggle() } label: {
                    AppIcon(isVisible ? "eye-off" : "eye", size: 21)
                        .foregroundStyle(Color(hex: 0x9CA3AF)).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isVisible ? "Esconder a senha" : "Mostrar a senha")
            }
        }
    }

    private var prompt: Text { Text(placeholder).foregroundStyle(FormPalette(scheme: scheme).placeholder) }
}

/// Mensagem de erro ou de sucesso dentro de formulários.
struct InlineMessage: View {
    enum Kind { case error, success }
    @Environment(\.colorScheme) private var scheme
    let text: String
    var kind: Kind = .error

    var body: some View {
        let isLight = scheme == .light
        let foreground = kind == .error ? Color(hex: isLight ? 0xB91C1C : 0xFCA5A5) : Color(hex: isLight ? 0x047857 : 0x6EE7B7)
        Label(text, systemImage: kind == .error ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
            .font(.play(.footnote))
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(
                (kind == .error ? Color.red : Color.brand).opacity(isLight ? 0.08 : 0.16),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .accessibilityElement(children: .combine)
    }
}
