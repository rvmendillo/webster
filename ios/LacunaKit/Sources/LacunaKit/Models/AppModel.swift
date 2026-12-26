import Foundation
import Observation

/// Opens the word database and the progress file.
@Observable @MainActor
public final class Opening {
    public enum State {
        case opening
        case ready(AppModel)
        case failed(String)
    }

    static let damaged = "Your progress file is damaged. You can restore a backup, or start again."

    public private(set) var state = State.opening
    private let words: String, progress: URL, services: Services, calendar: Calendar

    /// `words`: the word database in the app. `progress`: where the progress file is, or will be.
    public init(words: String, progress: URL, services: Services, calendar: Calendar = .current) {
        (self.words, self.progress, self.services, self.calendar) = (words, progress, services, calendar)
    }

    /// Reads both files away from the main thread, so that the first screen appears at once.
    public func open() async {
        let (words, progress, calendar) = (words, progress, calendar)
        do {
            let lexicon = try await Task.detached { try Lexicon(path: words) }.value
            let (bank, store, learner) = try await Task.detached {
                let bank = WordBank(lexicon), store = try ProgressStore(url: progress)
                return (bank, store, Learner(lexicon: lexicon, bank: bank, calendar: calendar, saved: try store.progress()))
            }.value
            state = .ready(try AppModel(bank: bank, store: store, learner: learner, services: services))
        } catch BackupError.damaged, BackupError.notOurs {
            state = .failed(Self.damaged)
        } catch let error as DatabaseError where error.isDamaged {
            state = .failed(Self.damaged)
        } catch BackupError.tooNew {
            state = .failed("Your progress was saved by a newer version of Lacuna. Update the app to open it.")
        } catch {
            state = .failed("Lacuna could not open its files. Free some space on the device and try again. (\(error))")
        }
    }

    /// Puts a backup in the place of a progress file that cannot be opened.
    public func restore(_ backup: URL) async {
        do { try Backup.restore(backup, over: progress) } catch {
            state = .failed((error as? BackupError)?.message ?? "The backup could not be read. (\(error))")
            return
        }
        state = .opening
        await open()
    }

    /// Moves a progress file that cannot be opened aside, and starts with a new one. Nothing is deleted.
    public func startAgain() async {
        let aside = progress.deletingLastPathComponent().appendingPathComponent("progress damaged \(Int(services.now().timeIntervalSince1970)).sqlite")
        try? FileManager.default.moveItem(at: progress, to: aside)
        state = .opening
        await open()
    }
}

/// What the Today screen shows. It is worked out away from the main thread.
public struct Overview: Equatable, Sendable {
    /// When it was worked out, and from which edition of the learner.
    public let date: Date
    public let edition: Int
    public let known: Estimate
    /// The level from 0 to 100, over the whole dictionary.
    public let grade: Int
    public let funnel: Funnel
    public let plan: Plan
    public let forecast: Forecast
    /// The forecast rests on less than a week of use.
    public let isForecastEarly: Bool
    public let streak: Int
    public let answersToday: Int
    public let word: WordOfTheDay?
}

extension Learner {
    public func overview(_ now: Date, chosen: WordOfTheDay.Choice? = nil) -> Overview {
        let today = calendar.startOfDay(for: now), gaps = gaps()
        return Overview(date: now, edition: edition, known: known(now), grade: grade(now), funnel: funnel(), plan: plan(now, seed: UInt64(max(0, today.timeIntervalSince1970)), gaps: gaps), forecast: forecast(now),
                        isForecastEarly: isForecastEarly, streak: streak(now), answersToday: days[today] ?? 0, word: wordOfTheDay(gaps, now, chosen: chosen))
    }
}

/// The open app: the words, the learner, and everything that is saved. Every screen works through it.
@Observable @MainActor
public final class AppModel {
    public let lexicon: Lexicon
    public let bank: WordBank
    public let maker: QuestionMaker
    public let services: Services
    public private(set) var learner: Learner
    /// The session that is not finished yet.
    public private(set) var session: Session?
    public private(set) var results: [TestResult]
    public private(set) var days: [DayNote]
    public private(set) var quota: MerriamWebster.Quota
    public private(set) var overview: Overview?
    /// The word of the day, kept from the first look at it.
    @ObservationIgnored private(set) var choice: WordOfTheDay.Choice?
    /// Something the user must know, such as a full disk.
    public var notice: String?
    @ObservationIgnored private(set) var store: ProgressStore
    @ObservationIgnored private var unsaved: [Change] = []
    /// Their logo, kept until the app closes.
    @ObservationIgnored var logo: Data?
    /// Official entries that were looked up, kept until the app closes.
    var entries: [String: MerriamWebster.Reply] = [:]

    init(bank: WordBank, store: ProgressStore, learner: Learner, services: Services) throws {
        (lexicon, self.bank, self.store, self.learner, self.services) = (learner.lexicon, bank, store, learner, services)
        maker = QuestionMaker(learner.lexicon)
        (session, results, days, quota, choice) = (try store.session(), try store.results(), try store.days(), try store.quota(), try store.choice())
    }

    public var settings: Settings { learner.settings }
    public var now: Date { services.now() }

    /// Works out the Today screen again.
    public func refresh() async {
        let learner = learner, now = now, chosen = choice
        let found = await Task.detached { learner.overview(now, chosen: chosen) }.value
        // something changed meanwhile: whoever changed it asks again, and old numbers must not come up after new ones
        guard learner.edition == self.learner.edition else { return }
        overview = found
        guard let id = found.word?.word else { return }
        let new = WordOfTheDay.Choice(day: learner.calendar.startOfDay(for: now), word: lexicon.text(id), asked: learner.asked(id))
        if new != choice {
            choice = new
            save([.choice(new)])
        }
    }

    // MARK: changes

    /// Saves changes. When the disk is full they stay in memory, the user is told, and the next change tries again.
    func save(_ changes: [Change]) {
        unsaved += changes
        do {
            try store.save(unsaved)
            unsaved = []
            notice = nil
        } catch {
            notice = (error as? DatabaseError)?.isFull == true
                ? "The device is full. Your answers are kept as long as the app is open. Free some space, and they will be saved."
                : "Your last answers could not be saved yet. They are kept as long as the app is open."
        }
    }

    /// Keeps an answer, or several at once.
    func add(_ answer: Answer) { add([answer]) }
    func add(_ answers: [Answer]) { save(learner.add(answers)) }

    /// A Level test is over: the level is what it found.
    func measured(_ model: LevelModel, isPerfect: Bool) { learner.measured(model, isPerfect: isPerfect) }

    /// "I know it" or "I don't know it", said about one word.
    public func claim(_ id: WordID, _ known: Bool) { add(Answer(word: lexicon.text(id), kind: .claim, isRight: known, date: now, place: .quickSort)) }

    func teach(_ id: WordID) { save(learner.teach(id, at: now)) }

    public func skip(_ id: WordID, _ skip: Bool) {
        save(learner.skip(id, skip))
        if skip, session != nil { change { $0.drop(lexicon.text(id)) } }
    }

    public func change(_ settings: Settings) { save(learner.change(settings)) }

    /// Keeps a result, and the numbers of today for the chart.
    func add(_ result: TestResult) {
        save([.result(result)])
        results.insert(result, at: 0)
        noteToday()
    }

    func noteToday() {
        let note = learner.note(now)
        save([.day(note)])
        days = days.filter { $0.day != note.day } + [note]
    }

    /// Takes the last step in sorting back: the learner as they were before it.
    func undo(_ answer: Answer, to learner: Learner) {
        self.learner = learner
        save([.takeBack(answer)])
    }

    func countLookup() -> Bool {
        guard quota.take(now, calendar: learner.calendar) else { return false }
        save([.quota(quota)])
        return true
    }

    // MARK: the session

    /// Starts today's session: what the Today screen promised, unless something changed since.
    public func startSession(minutes: Int? = nil) {
        let seed = services.seed()
        if minutes == nil, let overview, overview.edition == learner.edition, learner.calendar.isDate(overview.date, inSameDayAs: now) {
            begin(overview.plan, seed: seed)
        } else {
            begin(learner.plan(now, minutes: minutes, seed: seed), seed: seed)
        }
    }

    /// Starts a session of these words, such as those missed in a test. In an open session they come first, and then the rest goes on.
    public func study(_ words: [WordID]) {
        var seen = Set<WordID>()
        let targets = words.map(learner.studied).filter { seen.insert($0).inserted }
        let plan = Plan(reviews: targets.filter { learner.cards[$0] != nil }, new: targets.filter { learner.cards[$0] == nil }, checks: [], waiting: 0, seconds: 0)
        guard session?.isOver == false else { return begin(plan, seed: services.seed()) }
        let isCertain = learner.isCertainGap
        change { $0.putFirst(plan, lexicon: lexicon, isCertain: isCertain) }
    }

    private func begin(_ plan: Plan, seed: UInt64) {
        let learner = learner
        session = plan.isEmpty ? nil : Session(plan: plan, lexicon: lexicon, isCertain: learner.isCertainGap, started: now, seed: seed)
        save([.session(session)])
    }

    /// Changes the open session and saves it.
    func change(_ body: (inout Session) -> Void) {
        guard var changed = session else { return }
        body(&changed)
        session = changed
        save([.session(changed)])
    }

    /// Closes the session. What was answered stays.
    public func endSession() {
        session = nil
        save([.session(nil)])
        noteToday()
        copyToFolder()
    }

    // MARK: backup

    /// Writes a backup to a new file in the temporary folder, for the share sheet.
    public func makeBackup() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(Backup.name(now, calendar: learner.calendar))
        try Backup.write(store, to: url)
        return url
    }

    /// Replaces all progress by a backup. If anything is wrong with the file, nothing changes.
    public func restore(_ url: URL) throws {
        _ = try Backup.inspect(url)
        let target = store.url
        store.close()
        defer { reopen(target) }
        try Backup.restore(url, over: target)
    }

    /// Deletes every answer, result and setting on this device.
    public func erase() throws {
        let target = store.url
        store.close()
        defer { reopen(target) }
        try FileManager.default.removeItem(at: target)
    }

    private func reopen(_ url: URL) {
        do {
            store = try ProgressStore(url: url)
            learner = Learner(lexicon: lexicon, bank: bank, calendar: learner.calendar, saved: try store.progress(), edition: learner.edition + 1) // or the screens would keep the old numbers
            (session, results, days, quota, choice) = (try store.session(), try store.results(), try store.days(), try store.quota(), try store.choice())
            (unsaved, overview, notice) = ([], nil, nil)
        } catch {
            notice = "Your progress could not be opened again. Close Lacuna and open it once more."
        }
    }

    /// Copies progress to the folder the user picked, one file a day, and keeps the last seven.
    func copyToFolder() {
        guard services.folder.name != nil else { return }
        do {
            try services.folder.use { folder in
                try Backup.write(store, to: folder.appendingPathComponent(Backup.name(now, calendar: learner.calendar)))
                try Backup.removeOldCopies(in: folder)
            }
        } catch {
            notice = "The copy of your progress could not be written to the folder you chose. Check the folder in Settings."
        }
    }
}
