import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

/// Gera QR Codes com o CoreImage (sem dependências). Fundo branco e módulos escuros para leitura em qualquer tema.
enum QRCodeImage {
    static func make(from text: String, scale: CGFloat = 10) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let context = CIContext()
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}

/// QR em cartão branco, nítido (sem interpolação) e acessível.
struct QRCodeView: View {
    let text: String
    var size: CGFloat = 170
    var label = "QR Code"

    var body: some View {
        Group {
            if let image = QRCodeImage.make(from: text) {
                Image(uiImage: image)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: "qrcode").resizable().scaledToFit().foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .frame(width: size, height: size)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement()
        .accessibilityLabel(label)
    }
}
