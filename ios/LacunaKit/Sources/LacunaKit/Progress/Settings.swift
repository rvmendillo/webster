import Foundation

/// The user's own rules. New settings get a default, so an old file still opens.
public struct Settings: Codable, Equatable, Sendable {
    public static let minuteChoices = [5, 10, 15, 20, 30, 45, 60, 90]
    public static let retentionChoices = [0.8, 0.85, 0.9, 0.95]

    public var minutes = 15
    public var bar = Bar.meaning
    public var tiers: Set<Tier> = Set(Tier.allCases)
    /// Study every derived word on its own, not only the head of its family.
    public var includesDerived = false
    /// Offensive words may be asked. They are always in the dictionary, and never wrong options.
    public var includesOffensive = false
    /// Assume nothing: a word leaves the list only when questions prove it, and "I know it" is no proof.
    public var checksEveryWord = false
    public var retention = 0.9
    /// Minutes after midnight, or nil for no reminder.
    public var reminder: Int?
    public var hasFinishedOnboarding = false

    public init() {}

    private enum CodingKeys: String, CodingKey { case minutes, bar, tiers, includesDerived, includesOffensive, checksEveryWord, retention, reminder, hasFinishedOnboarding }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let standard = Settings()
        minutes = (try? c.decode(Int.self, forKey: .minutes)).map { min(240, max(1, $0)) } ?? standard.minutes
        bar = (try? c.decode(Bar.self, forKey: .bar)) ?? standard.bar
        tiers = (try? c.decode(Set<Tier>.self, forKey: .tiers)).flatMap { $0.isEmpty ? nil : $0 } ?? standard.tiers
        includesDerived = (try? c.decode(Bool.self, forKey: .includesDerived)) ?? false
        includesOffensive = (try? c.decode(Bool.self, forKey: .includesOffensive)) ?? false
        checksEveryWord = (try? c.decode(Bool.self, forKey: .checksEveryWord)) ?? false
        retention = (try? c.decode(Double.self, forKey: .retention)).map { min(0.95, max(0.8, $0)) } ?? standard.retention
        reminder = (try? c.decodeIfPresent(Int.self, forKey: .reminder)).flatMap { $0 }.map { min(1439, max(0, $0)) }
        hasFinishedOnboarding = (try? c.decode(Bool.self, forKey: .hasFinishedOnboarding)) ?? false
    }
}
