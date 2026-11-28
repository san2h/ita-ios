import SwiftUI

/// Sub-aba Surf do +iTA (equivale ao `SurfForecastTab.jsx`).
struct SurfView: View {
    let model: SurfViewModel
    /// Só para os prints do CI: abre rolado até o fim (câmera e reportes).
    var startsAtBottom = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    CardTitle(text: "Surf report", symbol: "water.waves", tint: .brandSecondary)
                    Spacer()
                    Text("Previsão 7 dias")
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Color.brandSecondary.opacity(0.14), in: Capsule())
                        .foregroundStyle(Color.brandSecondary)
                }

                SurfDayPicker(days: model.days, selected: model.dayOffset) { model.select(dayOffset: $0) }
                SurfSpotPicker(spots: SurfSpot.all, selected: model.spot) { spot in
                    Task { await model.select(spot: spot) }
                }

                SurfSpotMapCard(spot: model.spot)

                SurfForecastCard(forecast: model.forecast, moon: model.moon, isLoading: model.state == .loading)

                if model.state == .failed {
                    HStack {
                        Label("Sem dados do mar agora.", systemImage: "wifi.exclamationmark").font(.play(.footnote))
                        Spacer()
                        Button("Tentar de novo") { Task { await model.load() } }.font(.play(.footnote, bold: true))
                    }
                    .padding(12)
                    .background(Color.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                TideChartCard(chart: model.tideChart, isEstimate: model.tideIsEstimate)

                LiveCameraCard()
                SurfReportsCard()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .defaultScrollAnchor(startsAtBottom ? .bottom : .top)
        .refreshable { await model.load() }
        .task { await model.load() }
    }
}
