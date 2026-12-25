import Foundation
import Observation

/// The page about one word, and what can be done there.
@Observable @MainActor
public final class WordModel {
    public let page: WordPage
    public private(set) var isLookingUp = false
    @ObservationIgnored private let app: AppModel

    public init(_ id: WordID, app: AppModel) {
        self.app = app
        page = app.page(id)
    }

    /// The word that is studied: this one, or the head of its family.
    public var studied: WordID { app.learner.studied(for: page.id) }
    public var status: Status { app.learner.status(of: studied) }
    public var explanation: String { app.learner.explanation(of: studied, app.now) }
    public var isSkipped: Bool { app.learner.skipped.contains(studied) }

    /// Tests that this word has no material for.
    public var excuse: String? {
        app.lexicon.hasContext(studied) ? nil : "There is no sentence to test this word in, so it is not asked in context."
    }

    public func say() { app.services.speaker.say(page.word.text) }

    /// "I know it" or "I don't know it", said on the page of a word.
    public func claim(_ known: Bool) {
        app.add(Answer(word: app.lexicon.text(studied), kind: .claim, isRight: known, date: app.now, place: .quickSort))
    }

    public func skip(_ skip: Bool) { app.skip(studied, skip) }

    /// Starts a session with only this word.
    public func study() { app.study([studied]) }

    // MARK: Merriam-Webster

    /// Their page about the word, for those without a key.
    public var website: URL { URL(string: "https://www.merriam-webster.com/dictionary/")!.appendingPathComponent(page.word.text) }

    /// What they answered since the app was opened.
    public var official: MerriamWebster.Reply? { app.entries[page.word.text] }

    /// One request, because the user asked for it.
    public func lookUp() async {
        guard !isLookingUp, let key = app.services.keys.read() else { return }
        guard app.countLookup() else {
            app.entries[page.word.text] = .limitReached
            return
        }
        isLookingUp = true
        let reply = await app.services.merriamWebster.lookUp(page.word.text, key: key, logo: app.logo)
        if case .entries(_, let logo) = reply { app.logo = logo }
        app.entries[page.word.text] = reply
        isLookingUp = false
    }
}
