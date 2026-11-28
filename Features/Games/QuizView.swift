import SwiftUI

struct QuizView: View {
    @State private var model = QuizViewModel()
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Group {
            if model.level == nil { levelPicker }
            else if model.isFinished { finished }
            else { question }
        }
        .navigationTitle("Quiz Itacaré")
        .navigationBarTitleDisplayMode(.inline)
        .onReceive(timer) { _ in model.tick() }
        .onChange(of: model.selected) { _, new in
            guard new != nil else { return }
            Task { try? await Task.sleep(nanoseconds: 1_500_000_000); model.advance() }
        }
    }

    private var levelPicker: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Escolha seu nível de conhecimento sobre Itacaré.")
                    .font(.play(.subheadline)).foregroundStyle(.secondary)
                ForEach(QuizLevel.allCases) { level in
                    Button { model.start(level) } label: {
                        HStack(spacing: 14) {
                            Image(systemName: level.symbol).font(.title3).foregroundStyle(.white)
                                .frame(width: 44, height: 44).background(Color.brandGradient, in: RoundedRectangle(cornerRadius: 12))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(level.title).font(.play(.headline, bold: true))
                                Text("\(level.questions.count) perguntas · \(level.secondsPerQuestion) s cada")
                                    .font(.play(.caption)).foregroundStyle(.secondary)
                            }
                            Spacer()
                            let best = model.best(for: level)
                            if best > 0 { Label("\(best)", systemImage: "trophy.fill").font(.play(.caption, bold: true)).foregroundStyle(Color.partnerGold) }
                        }
                        .padding(14)
                        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
                    }.buttonStyle(.plain)
                }
                Text("A pontuação fica só no seu aparelho.").font(.play(.caption)).foregroundStyle(.secondary).padding(.top, 4)
            }.padding()
        }
    }

    @ViewBuilder private var question: some View {
        if let q = model.current, let level = model.level {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("\(model.index + 1)/\(model.questions.count)").font(.play(.subheadline, bold: true))
                        Spacer()
                        if model.streak > 1 { Label("\(model.streak)", systemImage: "flame.fill").foregroundStyle(.orange) }
                        Label("\(model.score)", systemImage: "star.fill").foregroundStyle(Color.partnerGold)
                    }.font(.play(.subheadline, bold: true))
                    ProgressView(value: Double(model.secondsLeft), total: Double(level.secondsPerQuestion))
                        .tint(model.secondsLeft <= 2 ? Color.red : Color.brand)
                        .accessibilityLabel("Tempo restante").accessibilityValue("\(model.secondsLeft) segundos")
                    Text(q.text).font(.play(.title3, bold: true)).fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(q.options.enumerated()), id: \.offset) { i, opt in
                        Button { model.answer(i) } label: {
                            HStack {
                                Text(opt).multilineTextAlignment(.leading)
                                Spacer()
                                if model.showsResult && i == q.answer { Image(systemName: "checkmark.circle.fill") }
                                else if model.selected == i { Image(systemName: "xmark.circle.fill") }
                            }
                            .font(.play(.body, bold: true)).padding(14).frame(maxWidth: .infinity, alignment: .leading)
                            .background(background(i, q), in: RoundedRectangle(cornerRadius: 14))
                            .foregroundStyle(model.showsResult && (i == q.answer || model.selected == i) ? Color.white : Color.primary)
                        }
                        .buttonStyle(.plain).disabled(model.showsResult)
                    }
                    if model.selected == -1 { Text("Tempo esgotado!").font(.play(.subheadline, bold: true)).foregroundStyle(.red) }
                }.padding()
            }
        }
    }

    private func background(_ i: Int, _ q: QuizQuestion) -> Color {
        guard model.showsResult else { return Color(.secondarySystemBackground) }
        if i == q.answer { return .green }
        if model.selected == i { return .red }
        return Color(.secondarySystemBackground)
    }

    private var finished: some View {
        VStack(spacing: 14) {
            Image(systemName: "trophy.fill").font(.system(size: 56)).foregroundStyle(Color.partnerGold)
            Text("\(model.score) pontos").font(.play(.largeTitle, bold: true))
            Text("Você acertou \(model.correctCount) de \(model.questions.count)").font(.play(.body)).foregroundStyle(.secondary)
            if model.isNewRecord { Label("Novo recorde!", systemImage: "sparkles").font(.play(.headline, bold: true)).foregroundStyle(.orange) }
            Button("Jogar de novo") { model.reset() }.buttonStyle(.brandPrimary).padding(.top, 8)
        }.padding()
    }
}
