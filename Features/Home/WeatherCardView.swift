import SwiftUI
import UIKit

/// Quadros do fundo animado do card de surf (convertidos dos GIFs do app web).
enum TideFrames {
    enum Kind: String, CaseIterable {
        case high, midrising, midfalling, low

        /// Tempo de cada quadro (os GIFs originais: 215 ms o de maré cheia, 700 ms os demais).
        var interval: TimeInterval { self == .high ? 0.215 : 0.7 }
    }

    /// Mesma regra do WeatherCard.jsx: >65% cheia, <35% secando, no meio depende de estar enchendo.
    static func kind(for tide: TideState?) -> Kind {
        guard let tide else { return .midrising }
        if tide.percent > 65 { return .high }
        if tide.percent < 35 { return .low }
        return tide.direction == .rising ? .midrising : .midfalling
    }

    private static var cache: [Kind: [UIImage]] = [:]

    static func images(_ kind: Kind) -> [UIImage] {
        if let cached = cache[kind] { return cached }
        var frames: [UIImage] = []
        var index = 0
        while let url = Bundle.main.url(forResource: String(format: "tide_%@_%02d", kind.rawValue, index), withExtension: "jpg"),
              let image = UIImage(contentsOfFile: url.path) {
            frames.append(image)
            index += 1
        }
        cache[kind] = frames
        return frames
    }
}

private struct TideBackground: View {
    let tide: TideState?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let kind = TideFrames.kind(for: tide)
        let frames = TideFrames.images(kind)
        Group {
            if frames.isEmpty {
                LinearGradient(colors: [.brandSecondary, .brandTeal], startPoint: .top, endPoint: .bottom)
            } else if reduceMotion || frames.count < 2 {
                Image(uiImage: frames[0]).resizable().scaledToFill()
            } else {
                TimelineView(.periodic(from: .now, by: kind.interval)) { context in
                    let tick = Int(context.date.timeIntervalSinceReferenceDate / kind.interval)
                    Image(uiImage: frames[tick % frames.count]).resizable().scaledToFill()
                }
            }
        }
        .overlay(Color.black.opacity(0.12))
        .accessibilityHidden(true)
    }
}

/// Card "Surf – Itacaré" da Home: ondas, período, energia, vento, lua e maré.
struct WeatherCardView: View {
    let conditions: SeaConditions?
    let isLoading: Bool

    var body: some View {
        VStack(spacing: 6) {
            header
            HStack(spacing: 6) {
                tile(symbol: "water.waves", tint: .brandSecondary,
                     value: conditions.map { String(format: "%.1fm", $0.waveHeight) } ?? "--",
                     valueColor: waveColor,
                     footer: conditions.map { AnyView(direction($0.swellDirection, degrees: $0.swellDegrees, tint: .brandSecondary)) }
                        ?? AnyView(Text("--")))
                tile(symbol: "timer", tint: .indigo,
                     value: conditions.map { "\($0.wavePeriod)s" } ?? "--",
                     footer: AnyView(Text("PERÍODO")))
                tile(symbol: "bolt.fill", tint: .partnerGold,
                     value: conditions.map { "\($0.energyKJ) kJ" } ?? "--",
                     footer: AnyView(Text("ENERGIA")))
                tile(symbol: "wind", tint: .brand,
                     value: conditions.map { "\($0.windKnots) kt" } ?? "--",
                     footer: conditions.map { AnyView(direction($0.windDirection, degrees: $0.windDegrees, tint: .brand)) }
                        ?? AnyView(Text("--")))
            }
            tideRow
        }
        .padding(10)
        .background { TideBackground(tide: conditions?.tide) }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    private var waveColor: Color {
        guard let height = conditions?.waveHeight else { return .white }
        return height > 1.5 ? Color(hex: 0xFB7185) : height > 0.7 ? .partnerGold : Color(hex: 0x34D399)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Circle().fill(Color.brand).frame(width: 7, height: 7)
            Text("SURF · ITACARÉ")
                .font(.play(.caption, bold: true))
            if isLoading { ProgressView().controlSize(.mini) }
            Spacer(minLength: 4)
            if let conditions {
                Label(conditions.moonPhase.uppercased(), systemImage: Self.moonSymbol(conditions.moonPhase))
                    .labelStyle(.titleAndIcon)
                Text(conditions.condition)
                Label("\(conditions.airTemperature)°C", systemImage: "sun.max.fill")
                    .foregroundStyle(.primary)
                    .symbolRenderingMode(.multicolor)
            }
        }
        .font(.play(.caption2, bold: true))
        .foregroundStyle(Color(hex: 0x334155))
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(.white.opacity(0.88), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var tideRow: some View {
        HStack(spacing: 6) {
            if let tide = conditions?.tide {
                Image(systemName: tide.direction == .rising ? "chevron.up" : "chevron.down")
                    .foregroundStyle(tide.direction == .rising ? Color.brandSecondary : Color(hex: 0xD97706))
                Text("\(tide.statusName) até \(tide.nextTime) (~\(String(format: "%.1f", tide.nextHeight))m)")
            } else {
                Text(isLoading ? "Calculando maré…" : "Maré indisponível")
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(Color.brandSecondary)
        }
        .font(.play(.caption, bold: true))
        .foregroundStyle(Color(hex: 0x334155))
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(.white.opacity(0.88), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func tile(symbol: String, tint: Color, value: String, valueColor: Color = .white, footer: AnyView) -> some View {
        VStack(spacing: 3) {
            Image(systemName: symbol).foregroundStyle(tint).font(.system(size: 15, weight: .semibold))
            Text(value).font(.play(.footnote, bold: true)).foregroundStyle(valueColor)
                .lineLimit(1).minimumScaleFactor(0.7)
            footer.font(.play(.caption2, bold: true)).foregroundStyle(.white.opacity(0.85))
        }
        .frame(maxWidth: .infinity, minHeight: 66)
        .padding(.vertical, 6)
        .background(Color(hex: 0x0F172A, opacity: 0.8), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    /// "SE ↗": a seta aponta para onde a onda/vento vai (a direção informada é de onde vem).
    private func direction(_ name: String, degrees: Double, tint: Color) -> some View {
        HStack(spacing: 2) {
            Text(name)
            Image(systemName: "location.north.fill")
                .font(.system(size: 9))
                .foregroundStyle(tint)
                .rotationEffect(.degrees(degrees + 180))
        }
    }

    static func moonSymbol(_ phase: String) -> String {
        switch phase {
        case "Nova": "moonphase.new.moon"
        case "Crescente": "moonphase.waxing.crescent"
        case "Cheia": "moonphase.full.moon"
        default: "moonphase.waning.crescent"
        }
    }
}
