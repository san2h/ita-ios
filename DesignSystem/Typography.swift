import SwiftUI
import UIKit

/// Fonte da marca: Play (Google Fonts, licença OFL — ver Resources/Fonts/OFL.txt).
/// Mesma fonte do app web (tailwind.config.js → fontFamily.sans).
/// Só existem os pesos Regular e Bold; pesos intermediários caem no mais próximo.
enum PlayFont {
    static let regular = "Play-Regular"
    static let bold = "Play-Bold"

    /// Versão UIKit (barras de navegação e abas), escalando com Dynamic Type.
    static func uiFont(_ style: UIFont.TextStyle, size: CGFloat, bold: Bool) -> UIFont {
        let base = UIFont(name: bold ? Self.bold : Self.regular, size: size)
            ?? .systemFont(ofSize: size, weight: bold ? .bold : .regular)
        return UIFontMetrics(forTextStyle: style).scaledFont(for: base)
    }
}

extension Font {
    /// Play com Dynamic Type: cresce/diminui junto com o tamanho de texto do sistema.
    /// `headline` é bold por padrão, como no SF Pro.
    static func play(_ style: Font.TextStyle = .body, bold: Bool? = nil) -> Font {
        let isBold = bold ?? (style == .headline)
        return .custom(isBold ? PlayFont.bold : PlayFont.regular, size: style.playBaseSize, relativeTo: style)
    }
}

extension Font.TextStyle {
    /// Tamanhos padrão do iOS no tamanho de texto "Grande" (default).
    var playBaseSize: CGFloat {
        switch self {
        case .largeTitle: 34
        case .title: 28
        case .title2: 22
        case .title3: 20
        case .headline: 17
        case .body: 17
        case .callout: 16
        case .subheadline: 15
        case .footnote: 13
        case .caption: 12
        case .caption2: 11
        default: 17
        }
    }
}

enum AppAppearance {
    /// Aplica a Play nos títulos de navegação e nos rótulos da barra de abas (componentes UIKit).
    static func configure() {
        let navigation = UINavigationBar.appearance()
        navigation.largeTitleTextAttributes = [.font: PlayFont.uiFont(.largeTitle, size: 34, bold: true)]
        navigation.titleTextAttributes = [.font: PlayFont.uiFont(.headline, size: 17, bold: true)]

        let tabFont = PlayFont.uiFont(.caption2, size: 10, bold: true)
        UITabBarItem.appearance().setTitleTextAttributes([.font: tabFont], for: .normal)
        UITabBarItem.appearance().setTitleTextAttributes([.font: tabFont], for: .selected)
    }
}
