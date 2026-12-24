import SwiftUI

/// Ícones do Android (Lucide, licença ISC em `ThirdParty/lucide-LICENSE.txt`, e os desenhos próprios: farol, onda, kombi, paz).
/// Ficam em `Assets.xcassets/Icons` como `ic-<nome>` e recebem a cor do texto.
struct AppIcon: View {
    let name: String
    var size: CGFloat = 20

    init(_ name: String, size: CGFloat = 20) { self.name = name; self.size = size }

    var body: some View {
        Image("ic-\(name)")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Fundo navy das telas (as listas do sistema deixam ele aparecer).
extension View {
    func nightBackground() -> some View {
        scrollContentBackground(.hidden)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.night.ignoresSafeArea())
    }
}
