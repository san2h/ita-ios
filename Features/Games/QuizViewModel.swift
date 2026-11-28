import Foundation
import Observation

enum QuizLevel: String, CaseIterable, Identifiable {
    case turista, morador, local

    var id: String { rawValue }
    var title: String { switch self { case .turista: "Turista"; case .morador: "Morador"; case .local: "Local" } }
    var symbol: String { switch self { case .turista: "camera.fill"; case .morador: "house.fill"; case .local: "leaf.fill" } }
    /// Segundos por pergunta (igual ao web).
    var secondsPerQuestion: Int { switch self { case .turista: 10; case .morador: 5; case .local: 3 } }
    var questions: [QuizQuestion] { switch self { case .turista: QuizBank.turista; case .morador: QuizBank.morador; case .local: QuizBank.local } }
}

/// Pontuação do web: acerto = 10 + 5 se já vinha acertando + 2 por segundo que sobrou.
enum QuizScoring {
    static func points(correct: Bool, streak: Int, secondsLeft: Int) -> Int {
        guard correct else { return 0 }
        return 10 + (streak > 0 ? 5 : 0) + max(0, secondsLeft) * 2
    }
}

/// Recorde por nível, guardado só no aparelho (o web pagava Itacoins pelo cliente; aqui não há prêmio).
protocol QuizBestStore {
    func best(for level: QuizLevel) -> Int
    func save(_ score: Int, for level: QuizLevel)
}

struct UserDefaultsQuizBest: QuizBestStore {
    var defaults: UserDefaults = .standard
    func best(for level: QuizLevel) -> Int { defaults.integer(forKey: "quiz.best.\(level.rawValue)") }
    func save(_ score: Int, for level: QuizLevel) {
        if score > best(for: level) { defaults.set(score, forKey: "quiz.best.\(level.rawValue)") }
    }
}

@MainActor
@Observable
final class QuizViewModel {
    private(set) var level: QuizLevel?
    private(set) var index = 0
    private(set) var score = 0
    private(set) var streak = 0
    private(set) var correctCount = 0
    private(set) var secondsLeft = 0
    private(set) var selected: Int?          // -1 = tempo esgotado
    private(set) var isFinished = false
    private(set) var isNewRecord = false

    private let store: QuizBestStore
    private let shuffle: ([QuizQuestion]) -> [QuizQuestion]
    private(set) var questions: [QuizQuestion] = []

    init(store: QuizBestStore = UserDefaultsQuizBest(), shuffle: @escaping ([QuizQuestion]) -> [QuizQuestion] = { $0.shuffled() }) {
        self.store = store
        self.shuffle = shuffle
    }

    var current: QuizQuestion? { questions.indices.contains(index) ? questions[index] : nil }
    var showsResult: Bool { selected != nil }
    func best(for level: QuizLevel) -> Int { store.best(for: level) }

    func start(_ level: QuizLevel) {
        self.level = level
        questions = shuffle(level.questions)
        index = 0; score = 0; streak = 0; correctCount = 0
        selected = nil; isFinished = false; isNewRecord = false
        secondsLeft = level.secondsPerQuestion
    }

    /// Chamado a cada segundo pela tela; ao zerar conta como erro.
    func tick() {
        guard level != nil, !isFinished, selected == nil else { return }
        secondsLeft -= 1
        if secondsLeft <= 0 { secondsLeft = 0; answer(-1) }
    }

    func answer(_ option: Int) {
        guard let q = current, selected == nil, !isFinished else { return }
        selected = option
        let correct = option == q.answer
        score += QuizScoring.points(correct: correct, streak: streak, secondsLeft: secondsLeft)
        if correct { streak += 1; correctCount += 1 } else { streak = 0 }
    }

    /// Chamado ~1,5 s depois de responder.
    func advance() {
        guard let level, selected != nil, !isFinished else { return }
        if index + 1 >= questions.count {
            isFinished = true
            isNewRecord = score > store.best(for: level) && score > 0
            store.save(score, for: level)
        } else {
            index += 1
            selected = nil
            secondsLeft = level.secondsPerQuestion
        }
    }

    func reset() { level = nil; questions = []; index = 0; score = 0; streak = 0; selected = nil; isFinished = false }
}
