import SwiftUI

/// Botão principal da marca (verde, largura total).
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.play(.headline))
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(.white)
            .background(Color.brand, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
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

/// Botão secundário claro (ex.: "Continuar com o Google").
struct LightButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.play(.headline))
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(.black)
            .background(.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var brandPrimary: PrimaryButtonStyle { PrimaryButtonStyle() }
}

extension ButtonStyle where Self == TintedButtonStyle {
    static var brandTinted: TintedButtonStyle { TintedButtonStyle() }
}

extension ButtonStyle where Self == LightButtonStyle {
    static var brandLight: LightButtonStyle { LightButtonStyle() }
}

/// Campo de formulário com ícone, no estilo dos cartões de login.
struct IconField<Field: View>: View {
    let systemImage: String
    @ViewBuilder var field: () -> Field

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                .foregroundStyle(.secondary)
                .frame(width: 22)
                .accessibilityHidden(true)
            field()
                .font(.play(.body))
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 50)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.white.opacity(0.12))
        )
    }
}

/// Mensagem de erro ou de sucesso dentro de formulários.
struct InlineMessage: View {
    enum Kind { case error, success }
    let text: String
    var kind: Kind = .error

    var body: some View {
        Label(text, systemImage: kind == .error ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
            .font(.play(.footnote))
            .foregroundStyle(kind == .error ? Color(hex: 0xFCA5A5) : Color(hex: 0x6EE7B7))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(
                (kind == .error ? Color.red : Color.brand).opacity(0.12),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
            .accessibilityElement(children: .combine)
    }
}
