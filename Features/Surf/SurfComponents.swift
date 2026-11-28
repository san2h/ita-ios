import Charts
import MapKit
import SwiftUI

private let dash = "—"

// MARK: Seleção de dia e pico

struct SurfDayPicker: View {
    let days: [SurfDay]
    let selected: Int
    let onSelect: (Int) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(days) { day in
                    Button { onSelect(day.offset) } label: {
                        VStack(spacing: 1) {
                            Text(day.label).font(.play(.subheadline, bold: true))
                            Text(day.dateText).font(.system(size: 10)).opacity(0.7)
                        }
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .foregroundStyle(day.offset == selected ? Color.white : Color.primary)
                        .background(day.offset == selected ? Color.brandSecondary : Color(.secondarySystemBackground), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(day.offset == selected ? .isSelected : [])
                    .accessibilityLabel("\(day.label), \(day.dateText)")
                }
            }
            .padding(.horizontal, 2)
        }
        .scrollClipDisabled()
    }
}

struct SurfSpotPicker: View {
    let spots: [SurfSpot]
    let selected: SurfSpot
    let onSelect: (SurfSpot) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(spots) { spot in
                    Button { onSelect(spot) } label: {
                        Label(spot.name, systemImage: "mappin.and.ellipse")
                            .font(.play(.footnote, bold: true))
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .foregroundStyle(spot == selected ? Color.white : Color.primary)
                            .background(spot == selected ? Color.brand : Color(.secondarySystemBackground), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(spot == selected ? .isSelected : [])
                }
            }
            .padding(.horizontal, 2)
        }
        .scrollClipDisabled()
    }
}

/// Satélite do pico (MapKit no lugar do iframe do Google Maps do web).
struct SurfSpotMapCard: View {
    let spot: SurfSpot

    var body: some View {
        Map(initialPosition: .camera(MapCamera(centerCoordinate: CLLocationCoordinate2D(latitude: spot.latitude, longitude: spot.longitude),
                                              distance: spot.mapDistance))) {
            Marker(spot.name, coordinate: CLLocationCoordinate2D(latitude: spot.latitude, longitude: spot.longitude))
                .tint(.red)
        }
        .mapStyle(.imagery)
        .allowsHitTesting(false)
        .id(spot.id)
        .frame(height: 150)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(alignment: .bottomLeading) {
            Label(spot.name, systemImage: "mappin")
                .font(.play(.footnote, bold: true))
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(10)
        }
        .accessibilityElement()
        .accessibilityLabel("Mapa de satélite do pico \(spot.name)")
    }
}

// MARK: Condições

struct SurfForecastCard: View {
    let forecast: SurfForecast?
    let moon: MoonPhase
    let isLoading: Bool

    private var windColor: Color {
        switch forecast?.windLevel {
        case .strong?: .red
        case .moderate?: .orange
        case .light?: .green
        case nil: .secondary
        }
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                block(symbol: "water.waves", tint: .brandSecondary, title: "Swell primário") {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(forecast?.waveRangeText ?? dash).font(.play(.headline, bold: true))
                        Text(swellDetail).font(.play(.caption)).foregroundStyle(.secondary)
                    }
                }
                block(symbol: "wind", tint: windColor, title: "Vento \(forecast?.windCardinal.map { "(\($0))" } ?? "")") {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Text(forecast?.windText ?? dash).font(.play(.headline, bold: true))
                            if let direction = forecast?.windDirection {
                                Image(systemName: "location.north.fill")
                                    .font(.caption)
                                    .foregroundStyle(windColor)
                                    .rotationEffect(.degrees(direction + 180))
                                    .accessibilityHidden(true)
                            }
                        }
                        Text("rajadas \(forecast?.gustText ?? dash)").font(.play(.caption)).foregroundStyle(.secondary)
                    }
                }
            }
            Divider()
            HStack {
                stat("drop.fill", .brandSecondary, "Água", forecast?.waterText ?? dash)
                stat("thermometer.sun.fill", .orange, "Ar", forecast?.airText ?? dash)
                stat(moon.symbol, .yellow, "Lua", moon.rawValue)
            }
            HStack(spacing: 8) {
                chip("tshirt.fill", "Lycra", .brandSecondary)
                chip("sun.max.fill", "FPS 30", .orange)
            }
        }
        .cardStyle()
        .redacted(reason: isLoading ? .placeholder : [])
    }

    private var swellDetail: String {
        let parts = [forecast?.swellFeetText, forecast?.periodText.map { "@ \($0)" }, forecast?.swellCardinal].compactMap { $0 }
        return parts.isEmpty ? dash : parts.joined(separator: " ")
    }

    private func block<Content: View>(symbol: String, tint: Color, title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: symbol)
                .foregroundStyle(tint)
                .frame(width: 32, height: 32)
                .background(tint.opacity(0.14), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title.uppercased()).font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary)
                content()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func stat(_ symbol: String, _ tint: Color, _ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Image(systemName: symbol).foregroundStyle(tint)
            Text(title.uppercased()).font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary)
            Text(value).font(.play(.footnote, bold: true)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func chip(_ symbol: String, _ text: String, _ tint: Color) -> some View {
        Label(text, systemImage: symbol)
            .font(.play(.caption, bold: true))
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(tint.opacity(0.14), in: Capsule())
            .foregroundStyle(tint)
    }
}

// MARK: Maré

/// Tábua de marés do dia. `chart` é opcional: sem pontos suficientes mostra "Montando gráfico…" (sem acessar o gráfico).
struct TideChartCard: View {
    let chart: TideChartData?
    let isEstimate: Bool

    private struct Sample: Identifiable { let hour: Double; let level: Double; var id: Double { hour } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                CardTitle(text: "Tábua de marés", symbol: "water.waves", tint: .brandSecondary)
                Spacer()
                Text(isEstimate ? "Cálculo estimado" : "Tábua")
                    .font(.system(size: 10, weight: .bold))
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background((isEstimate ? Color.orange : Color.green).opacity(0.16), in: Capsule())
                    .foregroundStyle(isEstimate ? Color.orange : Color.green)
            }
            if let chart {
                chartView(chart)
                markers(chart)
                if isEstimate {
                    Text("Sem tábua oficial para este dia: horários e alturas são uma estimativa e podem variar.")
                        .font(.play(.caption)).foregroundStyle(.secondary)
                }
            } else {
                ProgressView("Montando gráfico…")
                    .frame(maxWidth: .infinity, minHeight: 140)
            }
        }
        .cardStyle()
    }

    private func chartView(_ chart: TideChartData) -> some View {
        let samples = chart.samples().map { Sample(hour: $0.hour, level: $0.level) }
        let rising = chart.isRising ?? true
        return Chart {
            ForEach(samples) { sample in
                AreaMark(x: .value("Hora", sample.hour), y: .value("Altura", sample.level))
                    .foregroundStyle(LinearGradient(colors: [Color.brandSecondary.opacity(0.35), Color.brandSecondary.opacity(0.03)],
                                                    startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("Hora", sample.hour), y: .value("Altura", sample.level))
                    .foregroundStyle(Color.brandSecondary)
                    .lineStyle(StrokeStyle(lineWidth: 2.5))
            }
            ForEach(chart.todayMarkers, id: \.hour) { marker in
                PointMark(x: .value("Hora", marker.hour), y: .value("Altura", marker.level))
                    .symbolSize(40)
                    .foregroundStyle(marker.isHigh ? Color.green : Color.orange)
            }
            if let nowHour = chart.nowHour, let nowLevel = chart.nowLevel {
                RuleMark(x: .value("Agora", nowHour))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .foregroundStyle(Color.red.opacity(0.6))
                PointMark(x: .value("Agora", nowHour), y: .value("Altura", nowLevel))
                    .symbolSize(90)
                    .foregroundStyle(rising ? Color.blue : Color.cyan)
                    .annotation(position: .top, spacing: 4) {
                        Text(String(format: "%.1fm", nowLevel)).font(.system(size: 10, weight: .bold))
                    }
            }
        }
        .chartXScale(domain: 0...24)
        .chartYScale(domain: TideChartData.levelRange)
        .chartXAxis {
            AxisMarks(values: [0, 6, 12, 18, 24]) { value in
                AxisGridLine()
                AxisValueLabel { if let hour = value.as(Double.self) { Text("\(Int(hour))h") } }
            }
        }
        .chartYAxis {
            AxisMarks(values: [0, 0.8, 1.6, 2.4]) { value in
                AxisGridLine()
                AxisValueLabel { if let level = value.as(Double.self) { Text(String(format: "%.1f", level)) } }
            }
        }
        .frame(height: 170)
        .accessibilityLabel("Gráfico da maré do dia")
    }

    private func markers(_ chart: TideChartData) -> some View {
        HStack(spacing: 8) {
            ForEach(chart.todayMarkers, id: \.hour) { marker in
                VStack(spacing: 1) {
                    Text(marker.isHigh ? "Alta" : "Baixa").font(.system(size: 10, weight: .bold))
                        .foregroundStyle(marker.isHigh ? Color.green : Color.orange)
                    Text(marker.time).font(.play(.footnote, bold: true))
                    Text(String(format: "%.1fm", marker.level)).font(.system(size: 10)).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityElement(children: .combine)
            }
        }
    }
}

// MARK: Reportes (ainda não)

/// O web simula o envio (fotos de exemplo e "validação EXIF" falsa); aqui só entra quando houver upload real.
struct SurfReportsCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                CardTitle(text: "Reporte do mar", symbol: "camera.fill", tint: .brandTeal)
                Spacer()
                Text("Em breve").font(.system(size: 10, weight: .bold))
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(Color.brand.opacity(0.16), in: Capsule())
                    .foregroundStyle(Color.brand)
            }
            Text("Em breve você poderá enviar uma foto do mar na hora e ver os reportes da galera.")
                .font(.play(.footnote)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }
}
