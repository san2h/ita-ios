import SwiftUI

/// Fundo das telas de conta: creme (login e recuperar senha) ou foto (cadastro e boas-vindas), como no Android.
enum AuthBackdrop {
    case cream
    case register
    case onboarding
}

struct AuthBackground: View {
    var backdrop: AuthBackdrop = .cream

    var body: some View {
        Group {
            switch backdrop {
            case .cream: Color(hex: 0xFFFCF6)
            case .register: photo("RegisterBackground").overlay(Color.black.opacity(0.5))
            case .onboarding: photo("OnboardingBackground")
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private func photo(_ name: String) -> some View {
        Color.night.overlay { Image(name).resizable().scaledToFill() }.clipped()
    }
}

/// Letreiro +iTACARÉ com o farol. Sobre foto escura ganha um brilho claro em volta, para destacar.
struct AuthLogo: View {
    var width: CGFloat = 224
    var isOnDark = false

    var body: some View {
        Image("BrandLogo")
            .resizable()
            .scaledToFit()
            .frame(width: width)
            .shadow(color: .white.opacity(isOnDark ? 0.75 : 0), radius: isOnDark ? 5 : 0)
            .accessibilityLabel("+iTACARÉ")
    }
}

/// Cartão do formulário: branco no login, vidro escuro sobre foto.
struct AuthCard<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    @ViewBuilder var content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        VStack(spacing: 16, content: content)
            .padding(22)
            .frame(maxWidth: 430)
            .background {
                if scheme == .light {
                    shape.fill(.white.opacity(0.9)).shadow(color: Color(hex: 0x1E3A6E, opacity: 0.08), radius: 15, y: 8)
                } else {
                    shape.fill(.ultraThinMaterial).overlay(shape.fill(Color(hex: 0x111827, opacity: 0.4)))
                }
            }
            .overlay(shape.strokeBorder(scheme == .light ? Color(hex: 0xE2E8F0) : .white.opacity(0.10)))
    }
}

/// Texto com links para os Termos e a Política (`AppConfig`).
enum LegalText {
    static func links(before: String, after: String, linkColor: Color) -> AttributedString {
        func link(_ title: String, _ url: URL) -> AttributedString {
            var text = AttributedString(title)
            text.link = url
            text.foregroundColor = linkColor
            text.underlineStyle = Text.LineStyle(pattern: .solid)
            text.font = Font.custom(PlayFont.bold, size: 13, relativeTo: .footnote)
            return text
        }
        return AttributedString(before) + link("Termos de Uso", AppConfig.termsURL) + AttributedString(" e a ")
            + link("Política de Privacidade", AppConfig.privacyURL) + AttributedString(after)
    }
}

/// Campo de código de 6 dígitos. `.oneTimeCode` faz o teclado sugerir o código recebido por SMS ou e-mail.
struct OneTimeCodeField: View {
    @Environment(\.colorScheme) private var scheme
    @Binding var code: String

    var body: some View {
        let palette = FormPalette(scheme: scheme)
        TextField("", text: $code, prompt: Text("000000").foregroundStyle(palette.placeholder))
            .textContentType(.oneTimeCode)
            .keyboardType(.numberPad)
            .multilineTextAlignment(.center)
            .font(.custom(PlayFont.bold, size: 32, relativeTo: .title).monospacedDigit())
            .tracking(8)
            .foregroundStyle(palette.text)
            .frame(minHeight: 62)
            .background(palette.field, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(palette.line))
            .onChange(of: code) { _, newValue in
                let digits = String(newValue.filter(\.isNumber).prefix(6))
                if digits != newValue { code = digits }
            }
            .accessibilityLabel("Código de 6 dígitos")
    }
}
