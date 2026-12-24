import SwiftUI

/// Previsão compacta da Home, igual à do Android (`WeatherCard.jsx`): céu em cima com ondas, vento e temperatura;
/// abaixo do horizonte, o mar e a areia conforme a maré (0 a 2,6 m), com a maré escrita na faixa de areia.
struct WeatherCardView: View {
    let conditions: SeaConditions?
    let isLoading: Bool

    /// Acima disso o texto da altura ganha "+".
    static let maxDrawnWave = 2.0
    static let height: CGFloat = 76
    /// Posição da linha do horizonte (fração da altura).
    static let horizon: CGFloat = 0.46

    var body: some View {
        ZStack(alignment: .top) {
            TideScene(level: conditions?.tide.map { $0.currentHeight / 2.6 } ?? 0.5)
            ViewThatFits(in: .horizontal) {
                firstRow(1)
                firstRow(0.92)
                firstRow(0.84)
            }
                .frame(height: 28, alignment: .bottom)
                .padding(.top, Self.height * Self.horizon - 28)
        }
        .overlay(alignment: .bottom) { tideRow.frame(height: 17).padding(.bottom, 2) }
        .frame(height: Self.height)
        .foregroundStyle(Color(hex: 0x0F172A))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.4)))
        .environment(\.colorScheme, .light)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.summary(conditions))
    }

    // MARK: Linha 1

    /// `k` encolhe tudo por igual nas telas estreitas.
    private func firstRow(_ k: CGFloat) -> some View {
        let kmh = conditions.map { Self.kmh(knots: $0.windKnots) }
        let wind = Self.windColor(kmh)
        return HStack(alignment: .bottom, spacing: 3 * k) {
            WaveSurferIcon(height: conditions?.waveHeight)
                .frame(width: 44 * k, height: 32)
                .offset(y: 4)
            value(conditions.map { Self.number($0.waveHeight) }, unit: "m", k: k)
            if let wave = conditions?.waveHeight, wave > Self.maxDrawnWave { Text("+").font(Self.font(10 * k)).offset(y: -8) }
            value(conditions.map { "\($0.wavePeriod)" }, unit: "s", color: 0x475569, k: k)
            CompassNeedle(degrees: conditions?.swellDegrees, letters: conditions?.swellDirection, color: Color(hex: 0x0369A1))
            HStack(alignment: .bottom, spacing: 1) {
                AppIcon("zap", size: 16 * k).foregroundStyle(Color(hex: 0xF59E0B)).padding(.bottom, 3)
                value(conditions.map { "\($0.energyKJ)" }, unit: "kJ", color: 0xB45309, k: k)
            }

            Spacer(minLength: 0)

            AppIcon("wind", size: 17 * k).foregroundStyle(Color(hex: wind)).padding(.bottom, 3)
            value(kmh.map { "\($0)" }, unit: "", color: wind, k: k)
            Text("km/h").font(Self.font(9.5 * k)).foregroundStyle(Color(hex: 0x475569)).fixedSize().padding(.bottom, 4)
            CompassNeedle(degrees: conditions?.windDegrees, letters: conditions?.windDirection, color: Color(hex: wind))
            Group {
                if isLoading && conditions == nil {
                    ProgressView().controlSize(.small).frame(width: 34, height: 34)
                } else {
                    TemperatureBadge(temperature: conditions?.airTemperature, condition: conditions?.condition ?? "")
                }
            }
            .offset(y: 6)
        }
        .padding(.horizontal, 7)
    }

    private func value(_ text: String?, unit: String, color: UInt32 = 0x0F172A, k: CGFloat) -> some View {
        (Text(text ?? "--").font(Self.font(15.5 * k)) + Text(text == nil ? "" : unit).font(Self.font(10 * k)))
            .foregroundStyle(Color(hex: color))
            .lineLimit(1)
            .fixedSize()
            .padding(.bottom, 2)
    }

    // MARK: Linha 2 (maré)

    @ViewBuilder private var tideRow: some View {
        HStack(spacing: 5) {
            if let tide = conditions?.tide {
                TideGauge(level: tide.currentHeight / 2.6, isRising: tide.direction == .rising)
                Text("\(tide.statusName) até \(tide.nextTime)").font(Self.font(12.5)).foregroundStyle(Color(hex: 0x5B3A12))
                Text("· \(Self.number(tide.currentHeight)) m").font(Self.font(12.5)).foregroundStyle(Color(hex: 0x7A5A2E))
            } else {
                Text(isLoading ? "Carregando a maré…" : "Maré indisponível").font(Self.font(12.5)).foregroundStyle(Color(hex: 0x7A5A2E))
            }
        }
        .shadow(color: Color(hex: 0xFFF8E6, opacity: 0.9), radius: 2)
    }

    // MARK: Regras

    private static func font(_ size: CGFloat) -> Font { .custom(PlayFont.bold, fixedSize: size) }

    nonisolated static func number(_ value: Double) -> String { String(format: "%.1f", value).replacingOccurrences(of: ".", with: ",") }

    nonisolated static func kmh(knots: Int) -> Int { Int((Double(knots) * 1.852).rounded()) }

    /// Cor do vento: até 9 km/h verde, até 25 amarelo, acima vermelho.
    nonisolated static func windColor(_ kmh: Int?) -> UInt32 {
        guard let kmh else { return 0x475569 }
        return kmh < 9 ? 0x059669 : (kmh <= 25 ? 0xCA8A04 : 0xDC2626)
    }

    nonisolated static func summary(_ c: SeaConditions?) -> String {
        guard let c else { return "Previsão de Itacaré indisponível. Abrir o mapa." }
        let tide = c.tide.map { "maré \($0.statusName.lowercased()) até \($0.nextTime), \(number($0.currentHeight)) metros" } ?? "maré indisponível"
        return "Itacaré agora: \(c.airTemperature) graus, \(c.condition); ondas de \(number(c.waveHeight)) metros, \(c.wavePeriod) segundos, vindo de \(c.swellDirection), energia \(c.energyKJ) quilojoules; vento \(kmh(knots: c.windKnots)) quilômetros por hora de \(c.windDirection); \(tide)"
    }
}

/// Fundo: céu, horizonte, três camadas de mar em movimento e a areia, maior na maré seca.
private struct TideScene: View {
    /// 0 = seca, 1 = cheia máxima (2,6 m), quando a água chega à linha do horizonte.
    let level: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12, paused: reduceMotion)) { timeline in
            Canvas { context, size in
                draw(in: &context, size: size, time: reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate)
            }
        }
        .accessibilityHidden(true)
    }

    private func draw(in context: inout GraphicsContext, size: CGSize, time: Double) {
        let n = min(max(level, 0), 1)
        let zone = 1 - Double(WeatherCardView.horizon)
        let sand = 0.12 + 0.30 * (1 - n)
        let water = sand + (zone - sand) * (0.2 + 0.8 * n)
        let full = CGRect(origin: .zero, size: size)

        context.fill(Path(full), with: .linearGradient(Gradient(colors: [Color(hex: 0xD8EEFC), Color(hex: 0xB9DCF5)]),
                                                       startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
        context.fill(Path(CGRect(x: 0, y: size.height * WeatherCardView.horizon, width: size.width, height: 2)),
                     with: .color(Color(hex: 0x7FB8DD, opacity: 0.7)))

        let layers: [(UInt32, Double, Double, Double)] = [(0x8CC7EC, 0, 12, -1), (0x5FB0E0, zone * 0.12, 9, 1), (0x3D97CF, zone * 0.28, 15, -1)]
        for (color, offset, duration, direction) in layers {
            let top = size.height * CGFloat(1 - max(water - offset, 0)) - 2
            let phase = time / duration * direction * 2
            context.fill(wave(top: top, phase: phase, size: size), with: .color(Color(hex: color)))
        }

        let sandTop = size.height * CGFloat(1 - sand)
        var beach = Path()
        beach.move(to: CGPoint(x: 0, y: sandTop + 1))
        beach.addCurve(to: CGPoint(x: size.width, y: sandTop - 1), control1: CGPoint(x: size.width * 0.3, y: sandTop - 5),
                       control2: CGPoint(x: size.width * 0.6, y: sandTop + 1))
        beach.addLine(to: CGPoint(x: size.width, y: size.height))
        beach.addLine(to: CGPoint(x: 0, y: size.height))
        beach.closeSubpath()
        context.fill(beach, with: .linearGradient(Gradient(colors: [Color(hex: 0xE9D3A3), Color(hex: 0xDCC08A)]),
                                                  startPoint: CGPoint(x: 0, y: sandTop), endPoint: CGPoint(x: 0, y: size.height)))
    }

    private func wave(top: CGFloat, phase: Double, size: CGSize) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: size.height))
        var x: CGFloat = 0
        while x <= size.width + 4 {
            let angle = (Double(x / size.width) * 2 + phase) * 2 * Double.pi
            path.addLine(to: CGPoint(x: x, y: top + CGFloat(sin(angle)) * 1.5))
            x += 4
        }
        path.addLine(to: CGPoint(x: size.width + 4, y: size.height))
        path.closeSubpath()
        return path
    }
}

/// Agulha de bússola: aponta para onde a onda ou o vento vai (a direção informada é de onde vem).
private struct CompassNeedle: View {
    let degrees: Double?
    let letters: String?
    let color: Color

    var body: some View {
        if let degrees {
            VStack(spacing: 0) {
                Canvas { context, size in
                    context.scaleBy(x: size.width / 24, y: size.height / 24)
                    var cross = Path()
                    cross.move(to: CGPoint(x: 12, y: 2)); cross.addLine(to: CGPoint(x: 12, y: 22))
                    cross.move(to: CGPoint(x: 2, y: 12)); cross.addLine(to: CGPoint(x: 22, y: 12))
                    context.stroke(cross, with: .color(color.opacity(0.45)), style: StrokeStyle(lineWidth: 1, dash: [2, 1.5]))
                    context.translateBy(x: 12, y: 12)
                    context.rotate(by: .degrees(degrees + 180))
                    context.translateBy(x: -12, y: -12)
                    context.fill(Self.triangle(15), with: .color(color))
                    context.fill(Self.triangle(9), with: .color(.white))
                    context.stroke(Self.triangle(9), with: .color(color), style: StrokeStyle(lineWidth: 1.1, lineJoin: .round))
                    var tail = Path()
                    tail.move(to: CGPoint(x: 12, y: 13)); tail.addLine(to: CGPoint(x: 12, y: 19.5))
                    context.stroke(tail, with: .color(color), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
                }
                .frame(width: 17, height: 17)
                Text(letters ?? "").font(.custom(PlayFont.bold, fixedSize: 8.5)).foregroundStyle(color).lineLimit(1).fixedSize()
            }
            .frame(minWidth: 17)
            .padding(.bottom, 1)
        }
    }

    private static func triangle(_ side: CGFloat) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 12, y: 1.5))
        path.addLine(to: CGPoint(x: side, y: 9.5))
        path.addLine(to: CGPoint(x: 12, y: 13))
        path.closeSubpath()
        return path
    }
}

/// Temperatura dentro do sol desenhado à mão; com nuvem ou chuva, um selo pequeno no canto.
struct TemperatureBadge: View {
    let temperature: Int?
    let condition: String

    private static let outline = SVGPath.parse("M 15.4 5.9 C 20.6 5.6 24.3 9.6 24.2 14.7 C 24.1 19.9 20.3 24.2 15.1 24.1 C 9.9 24 5.8 20.1 6 14.9 C 6.2 10.1 9.6 6.3 14.6 6.1 C 15.6 6.1 16.4 6.4 17 6.8")
    private static let rays = SVGPath.parse("M 15.2 1.6 L 14.9 4.2 M 22.3 3.9 L 20.7 5.9 M 26.6 11.2 L 28.4 10.6 M 25.9 18.6 L 28 19.5 M 21.6 24.6 L 23 26.6 M 14.7 26 L 14.9 28.6 M 7.9 24.2 L 6.4 26 M 4 18.2 L 1.7 18.9 M 3.9 11.4 L 1.8 10.4 M 8.6 5.4 L 7.1 3.6")

    /// Selo do tempo (SF Symbol e cor) e se o sol aparece.
    nonisolated static func badge(for condition: String) -> (symbol: String?, color: UInt32, isSunny: Bool) {
        let c = condition.lowercased()
        if c.contains("trovo") || c.contains("tempest") { return ("cloud.bolt.fill", 0xD97706, false) }
        if c.contains("chuv") || c.contains("garoa") || c.contains("pancad") { return ("cloud.rain.fill", 0x0369A1, false) }
        if c.contains("nevoeiro") || c.contains("névoa") { return ("cloud.fog.fill", 0x475569, false) }
        if c.contains("parc") { return ("cloud.fill", 0x64748B, true) }
        if c.contains("nublado") { return ("cloud.fill", 0x475569, false) }
        return (nil, 0, true)
    }

    var body: some View {
        let badge = Self.badge(for: condition)
        let tint = Color(hex: badge.isSunny ? 0xF59E0B : 0x64748B)
        Canvas { context, size in
            context.scaleBy(x: size.width / 30, y: size.height / 30)
            context.stroke(Self.outline, with: .color(tint), style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))
            if badge.isSunny { context.stroke(Self.rays, with: .color(tint), style: StrokeStyle(lineWidth: 1.8, lineCap: .round)) }
        }
        .frame(width: 36, height: 36)
        .overlay {
            Text(temperature.map(String.init) ?? "--")
                .font(.custom(PlayFont.bold, fixedSize: 13))
                .foregroundStyle(Color(hex: 0x0F172A))
                .shadow(color: .white, radius: 1.5)
                .shadow(color: .white, radius: 1.5)
        }
        .overlay(alignment: .bottomTrailing) {
            if let symbol = badge.symbol {
                Image(systemName: symbol).font(.system(size: 11)).foregroundStyle(Color(hex: badge.color))
                    .shadow(color: .white, radius: 1).offset(x: 1, y: 3)
            }
        }
    }
}

/// Régua da maré: água até o nível atual e a seta no sentido da maré.
private struct TideGauge: View {
    let level: Double
    let isRising: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var up = false

    var body: some View {
        let n = min(max(level, 0), 1)
        ZStack(alignment: .bottom) {
            LinearGradient(colors: [Color(hex: 0xD8EEFC), Color(hex: 0xB9DCF5)], startPoint: .top, endPoint: .bottom)
            LinearGradient(colors: [Color(hex: 0x5FB0E0), Color(hex: 0x3D97CF)], startPoint: .top, endPoint: .bottom).frame(height: 15 * n)
            if n < 0.6 { Color(hex: 0xE3C98F).frame(height: 15 * (1 - n) * 0.3) }
        }
        .frame(width: 14, height: 15)
        .overlay {
            Image(systemName: isRising ? "chevron.up" : "chevron.down")
                .font(.system(size: 8, weight: .black))
                .foregroundStyle(.white)
                .shadow(color: Color(hex: 0x0F172A), radius: 0.8)
                .offset(y: up == isRising ? -1.5 : 1.5)
        }
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.white.opacity(0.9)))
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { up = true }
        }
    }
}
