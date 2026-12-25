import Foundation
import Observation

/// The study session on the screen: questions, lessons and the summary at the end.
@Observable @MainActor
public final class SessionModel {
    public enum Screen {
        case question(QuestionModel)
        case lesson(WordPage)
        case summary(Summary)
    }

    public struct Summary: Equatable, Sendable {
        public let right: Int, wrong: Int
        /// Words that turned out to be known, and words that were taught.
        public let found: [WordID], taught: [WordID]
        public let seconds: Double
        /// Words whose day has come and that did not fit.
        public let waiting: Int
        public var minutes: Int { max(1, Int((seconds / 60).rounded())) }
    }

    public private(set) var screen: Screen
    /// The step on the screen. The session can be somewhere else when words were chosen from a page on top of this one.
    @ObservationIgnored private var shown: Session.Step?
    @ObservationIgnored private let app: AppModel

    /// Goes on with the open session of the app. A session with no steps left is ended here, so there must be only one of these for a session.
    public init(app: AppModel) {
        self.app = app
        screen = .summary(Summary(right: 0, wrong: 0, found: [], taught: [], seconds: 0, waiting: 0))
        show()
    }

    public var progress: Double { app.session?.progress ?? 1 }
    public var stepsLeft: Int { app.session?.steps.count ?? 0 }

    /// Why this word is asked now.
    public var reason: String {
        switch shown ?? .lesson("") {
        case .review: "Due today"
        case .check: "New word: do you know it already?"
        case .lesson: "Lesson"
        case .retest: "Once more, after the lesson"
        case .assumedCheck: "Checking a word you probably know"
        }
    }

    /// Goes to the next step, after an answer was read or a lesson was studied.
    public func next() {
        if case .lesson(let page) = screen, app.session?.current == shown {
            app.teach(page.word.id)
            app.change { $0.readLesson() }
        }
        show()
    }

    /// Leaves out the word on the screen for good.
    public func skipWord() {
        guard let step = shown, let id = app.lexicon.number(of: step.word) else { return }
        app.skip(id, true)
        show()
    }

    /// "I can't listen now": no more Dictation until the next session.
    public func cannotListen() {
        app.change { $0.beSilent() }
        show()
    }

    private func screen(for step: Session.Step, _ id: WordID, _ session: Session) -> Screen? {
        if step.isLesson { return .lesson(app.page(id)) }
        // the same step gives the same question after the app was closed
        var random = SeededGenerator(seed: session.seed &+ UInt64(session.done) &* 7919)
        return app.maker.make(anyOf: app.learner.kinds(for: id, silent: session.isSilent, &random), for: id, &random).map { question in
            .question(QuestionModel(question, now: app.services.now) { [weak self] in self?.record($0, step: step) })
        }
    }

    private func show() {
        while let session = app.session, let step = session.current {
            // the word is not in this version of the word database, only its Dictation is left to check, or there is nothing to ask about it
            guard let id = app.lexicon.number(of: step.word), !(session.isSilent && step.place == .check && app.learner.neededSkill(id) == .dictation),
                  let next = screen(for: step, id, session) else {
                app.change { $0.drop(step.word) }
                continue
            }
            (screen, shown) = (next, step)
            return
        }
        finish()
    }

    private func record(_ outcomes: [QuestionModel.Outcome], step: Session.Step) {
        guard let outcome = outcomes.first, case .question(let model) = screen else { return }
        app.add(Answer(word: step.word, kind: model.question.kind, isRight: outcome.isRight, wasHard: outcome.wasHard, seconds: outcome.seconds, date: app.now, place: step.place))
        guard app.session?.current == step else { return } // the answer is kept, but it is not the turn of this word any more
        let isProven = app.learner.status(of: outcome.word).isDone
        app.change { $0.answer(right: outcome.isRight, isProven: isProven) }
    }

    private func finish() {
        shown = nil
        guard let session = app.session else {
            // it was ended somewhere else, so there is nothing left to count, but the last question must not stay for ever
            if case .summary = screen { return }
            screen = .summary(Summary(right: 0, wrong: 0, found: [], taught: [], seconds: 0, waiting: app.learner.due(app.now).count))
            return
        }
        let ids = { (words: [String]) in words.compactMap(self.app.lexicon.number) }
        screen = .summary(Summary(right: session.right, wrong: session.wrong, found: ids(session.found), taught: ids(session.taught), seconds: max(0, app.now.timeIntervalSince(session.started)),
                                  waiting: app.learner.due(app.now).count))
        app.endSession()
    }
}
