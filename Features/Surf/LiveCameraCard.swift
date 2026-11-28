import SwiftUI
import WebKit

/// Câmera ao vivo de Itacaré (YouTube). Só carrega ao tocar, para não gastar dados nem tocar vídeo sem querer.
struct LiveCameraCard: View {
    static let channelID = "UCZGZhZEMt876Awc3RIAEZzQ"
    static let embedURL = URL(string: "https://www.youtube.com/embed/live_stream?channel=\(channelID)&autoplay=1&mute=1&playsinline=1")!
    static let channelURL = URL(string: "https://www.youtube.com/channel/\(channelID)/live")!

    @State private var isPlaying = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                CardTitle(text: "Câmera ao vivo", symbol: "video.fill", tint: .red)
                Spacer()
                Text("Itacaré Surf").font(.system(size: 10, weight: .bold))
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(Color.brandSecondary.opacity(0.16), in: Capsule())
                    .foregroundStyle(Color.brandSecondary)
            }
            ZStack {
                if isPlaying {
                    YouTubeEmbed(url: Self.embedURL)
                } else {
                    Button { isPlaying = true } label: {
                        ZStack {
                            LinearGradient(colors: [Color(hex: 0x0B1B2E), Color(hex: 0x123A5C)], startPoint: .top, endPoint: .bottom)
                            VStack(spacing: 8) {
                                Image(systemName: "play.circle.fill").font(.system(size: 52))
                                Text("Ver câmera ao vivo").font(.play(.subheadline, bold: true))
                            }
                            .foregroundStyle(.white)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            Link(destination: Self.channelURL) {
                Label("Abrir no YouTube", systemImage: "arrow.up.right.square").font(.play(.footnote, bold: true))
            }
        }
        .cardStyle()
    }
}

private struct YouTubeEmbed: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.scrollView.isScrollEnabled = false
        view.isOpaque = false
        view.load(URLRequest(url: url))
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {}
}
