import Foundation
import Observation

/// The Words tab: search, and lists of words by where they stand.
@Observable @MainActor
public final class WordsModel {
    public enum Filter: String, CaseIterable, Identifiable, Sendable {
        case all, toLearn, learning, mastered, known, assumed, skipped

        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .all: "All words"
            case .toLearn: "To learn"
            case .learning: "Learning"
            case .mastered: "Mastered"
            case .known: "Known"
            case .assumed: "Assumed known"
            case .skipped: "Skipped"
            }
        }

        var statuses: Set<Status> {
            switch self {
            case .all: Set(Status.allCases)
            case .toLearn: [.new, .checking]
            case .learning: [.learning]
            case .mastered: [.mastered]
            case .known: [.known]
            case .assumed: [.assumed, .claimed]
            case .skipped: [.skipped]
            }
        }
    }

    public enum Order: String, CaseIterable, Identifiable, Sendable {
        case useful, alphabetical

        public var id: String { rawValue }
        public var title: String { self == .useful ? "Most useful first" : "A to Z" }
    }

    public struct Row: Equatable, Sendable, Identifiable {
        public let id: WordID
        public let text: String
        public let definition: String
        public let status: Status
        /// A derived word belongs to the family of another word.
        public let head: String?
    }

    nonisolated static let page = 100

    public var query = ""
    public var filter = Filter.all
    /// Only this set, or, when it is nil, the sets that were chosen in Settings.
    public var tier: Tier?
    public var order = Order.useful
    /// Only words that start with this letter.
    public var letter: String?
    public private(set) var rows: [Row] = []
    /// How many words there are in the list.
    public private(set) var count = 0
    /// The list is a search result.
    public private(set) var isSearch = false
    @ObservationIgnored private let app: AppModel
    @ObservationIgnored private var matches: [WordID] = []

    public init(app: AppModel) { self.app = app }

    /// Makes the list again, away from the main thread. A newer call cancels this one.
    public func update() async {
        let (learner, query, filter, tier, order, letter) = (app.learner, query, filter, tier, order, letter), isSearch = !query.trimmingCharacters(in: .whitespaces).isEmpty
        let task = Task.detached { () -> ([WordID], [Row]) in
            let found = isSearch ? learner.lexicon.search(query, limit: 200) : learner.words(filter, tier, order, letter)
            return (found, found.prefix(Self.page).map(learner.row))
        }
        let (found, first) = await task.value
        guard !Task.isCancelled else { return }
        (matches, rows, count, self.isSearch) = (found, first, found.count, isSearch)
    }

    /// Adds the next words when the end of the list comes into view.
    public func showMore(after row: Row) {
        guard row.id == rows.last?.id, rows.count < matches.count else { return }
        rows += matches[rows.count..<min(matches.count, rows.count + Self.page)].map(app.learner.row)
    }
}

extension Learner {
    func words(_ filter: WordsModel.Filter, _ tier: Tier?, _ order: WordsModel.Order, _ letter: String?) -> [WordID] {
        let all = order == .useful ? Array(lexicon.ids) : lexicon.alphabetical(), wanted = filter.statuses, tiers = tier.map { [$0] } ?? settings.tiers
        return all.filter { id in
            guard letter == nil || lexicon.letter(of: id) == letter else { return false }
            if filter == .all { return tiers.contains(lexicon.tier(id)) }
            // a word that was taught or skipped stays in its list when its set is switched off
            let isListed = tier == nil && (cards[id] != nil || skipped.contains(id)) || tiers.contains(lexicon.tier(id)) && studied(for: id) == id
            return isListed && wanted.contains(status(of: id))
        }
    }

    func row(_ id: WordID) -> WordsModel.Row {
        let head = lexicon.head(id)
        return WordsModel.Row(id: id, text: lexicon.text(id), definition: lexicon.definition(of: id), status: status(of: studied(for: id)), head: head == id ? nil : lexicon.text(head))
    }
}
