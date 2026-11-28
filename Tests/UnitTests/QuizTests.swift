import XCTest
@testable import Itacare

private final class MemoryBest: QuizBestStore {
    var values: [QuizLevel: Int] = [:]
    func best(for level: QuizLevel) -> Int { values[level] ?? 0 }
    func save(_ score: Int, for level: QuizLevel) { if score > best(for: level) { values[level] = score } }
}

final class QuizBankTests: XCTestCase {
    func testEveryQuestionIsWellFormed() {
        for level in QuizLevel.allCases {
            XCTAssertFalse(level.questions.isEmpty)
            for q in level.questions {
                XCTAssertEqual(q.options.count, 5, q.text)
                XCTAssertTrue(q.options.indices.contains(q.answer), q.text)
                XCTAssertEqual(Set(q.options).count, q.options.count, "opções repetidas: \(q.text)")
            }
        }
    }

    func testScoring() {
        XCTAssertEqual(QuizScoring.points(correct: false, streak: 3, secondsLeft: 9), 0)
        XCTAssertEqual(QuizScoring.points(correct: true, streak: 0, secondsLeft: 4), 18)
        XCTAssertEqual(QuizScoring.points(correct: true, streak: 2, secondsLeft: 4), 23)
    }
}

@MainActor
final class QuizViewModelTests: XCTestCase {
    func testFlowAndRecord() {
        let store = MemoryBest()
        let model = QuizViewModel(store: store, shuffle: { $0 })
        model.start(.turista)
        for i in 0..<model.questions.count {
            model.answer(model.questions[i].answer)
            XCTAssertTrue(model.showsResult)
            model.advance()
        }
        XCTAssertTrue(model.isFinished)
        XCTAssertEqual(model.correctCount, model.questions.count)
        XCTAssertTrue(model.isNewRecord)
        XCTAssertEqual(store.best(for: .turista), model.score)
    }

    func testTimeoutCountsAsWrongAndResetsStreak() {
        let model = QuizViewModel(store: MemoryBest(), shuffle: { $0 })
        model.start(.local)
        model.answer(model.questions[0].answer)
        model.advance()
        XCTAssertEqual(model.streak, 1)
        for _ in 0..<QuizLevel.local.secondsPerQuestion { model.tick() }
        XCTAssertEqual(model.selected, -1)
        XCTAssertEqual(model.streak, 0)
    }

    func testCannotAnswerTwice() {
        let model = QuizViewModel(store: MemoryBest(), shuffle: { $0 })
        model.start(.turista)
        model.answer(model.questions[0].answer)
        let s = model.score
        model.answer(model.questions[0].answer)
        XCTAssertEqual(model.score, s)
    }
}

final class StandaloneScreenTests: XCTestCase {
    func testActionsMapToScreens() {
        XCTAssertEqual(StandaloneScreen(actionID: "events"), .events)
        XCTAssertEqual(StandaloneScreen(actionID: "games"), .quiz)
        XCTAssertEqual(StandaloneScreen(actionID: "atitude"), .atitude)
        XCTAssertNil(StandaloneScreen(actionID: "surf"))
    }
}
