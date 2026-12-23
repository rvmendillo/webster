import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Looks up one word in Merriam-Webster's Collegiate Dictionary, with the user's own free key, when the user asks for it.
///
/// Their terms: no automatic lookups, at most 1,000 a day, nothing stored, their logo with their content, no commercial use.
/// So there is one request for one tap, a counter, and no cache on the disk.
public struct MerriamWebster: Sendable {
    public typealias Fetch = @Sendable (URLRequest) async throws -> (Data, Int)

    public static let dailyLimit = 1000
    public static let site = URL(string: "https://dictionaryapi.com/register/index")!
    static let api = URL(string: "https://www.dictionaryapi.com/api/v3/references/collegiate/json/")!
    static let logo = URL(string: "https://www.dictionaryapi.com/images/info/branding-guidelines/MWLogo_LightBG_120x120_2x.png")!

    public enum Reply: Equatable, Sendable {
        /// The entries, and their logo, which must be shown with them.
        case entries([OfficialEntry], logo: Data)
        /// They do not have the word, and suggest others.
        case suggestions([String])
        case badKey
        case offline
        case limitReached
        case failed

        public var message: String? {
            switch self {
            case .entries: nil
            case .suggestions(let words): words.isEmpty ? "Merriam-Webster has no entry for this word." : "Merriam-Webster has no entry for this word. Did you mean one of these?"
            case .badKey: "Merriam-Webster did not accept the key. Check it in Settings: it must be a key for the Collegiate Dictionary."
            case .offline: "No connection. The rest of the page works without one."
            case .limitReached: "You have made 1,000 lookups today, the most that Merriam-Webster allows. The count starts again tomorrow."
            case .failed: "Merriam-Webster could not answer. Try again later."
            }
        }
    }

    /// How many lookups were made on a day.
    public struct Quota: Codable, Equatable, Sendable {
        public private(set) var day: Date
        public private(set) var used: Int

        public init(day: Date = .distantPast, used: Int = 0) { (self.day, self.used) = (day, used) }

        /// Counts one lookup. False when none is left today.
        mutating func take(_ now: Date, calendar: Calendar) -> Bool {
            if !calendar.isDate(day, inSameDayAs: now) { self = Quota(day: calendar.startOfDay(for: now)) }
            guard used < MerriamWebster.dailyLimit else { return false }
            used += 1
            return true
        }
    }

    let api: URL
    let logo: URL
    let fetch: Fetch

    /// `api` and `logo` are changed only by tests, which never talk to Merriam-Webster.
    public init(api: URL? = nil, logo: URL? = nil, fetch: @escaping Fetch = MerriamWebster.fetchWithoutTraces) {
        self.api = api ?? Self.api
        self.logo = logo ?? Self.logo
        self.fetch = fetch
    }

    /// A key is written as a UUID: 32 hexadecimal digits in five groups.
    public static func isPlausible(key: String) -> Bool { key.range(of: "^[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}$", options: .regularExpression) != nil }

    func request(_ word: String, key: String) -> URLRequest? {
        var parts = URLComponents(url: api.appendingPathComponent(word), resolvingAgainstBaseURL: false)
        parts?.queryItems = [URLQueryItem(name: "key", value: key)]
        return parts?.url.map { URLRequest(url: $0, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15) }
    }

    /// One request for the entry, and one for their logo until it is known.
    func lookUp(_ word: String, key: String, logo known: Data?) async -> Reply {
        guard Self.isPlausible(key: key), let request = request(word, key: key) else { return .badKey }
        do {
            let (data, status) = try await fetch(request)
            switch status {
            case 200: break
            case 401, 403: return .badKey
            default: return .failed
            }
            switch OfficialReply.read(data) {
            case .badKey: return .badKey
            case .unreadable: return .failed
            case .suggestions(let words): return .suggestions(words)
            case .entries(let entries):
                if let known { return .entries(entries, logo: known) }
                let (image, code) = try await fetch(URLRequest(url: logo, timeoutInterval: 15))
                return code == 200 && !image.isEmpty ? .entries(entries, logo: image) : .failed // their content is never shown without their logo
            }
        } catch {
            return .offline
        }
    }

    /// Leaves nothing on the disk: no cache, no cookies.
    @Sendable public static func fetchWithoutTraces(_ request: URLRequest) async throws -> (Data, Int) {
        let settings = URLSessionConfiguration.ephemeral
        settings.urlCache = nil
        settings.httpCookieStorage = nil
        let session = URLSession(configuration: settings)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }
}
