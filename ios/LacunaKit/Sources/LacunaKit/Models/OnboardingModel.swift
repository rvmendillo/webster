import Foundation
import Observation

/// The first minutes with the app.
@Observable @MainActor
public final class OnboardingModel {
    public enum Page: Int, CaseIterable, Sendable {
        /// What the app does, how it finds the gaps, and what mastered means.
        case idea, gaps, mastery
        case minutes
        /// The Level test: take it now or later.
        case test
        case testing
        case result
    }

    public private(set) var page = Page.idea
    public var minutes: Int
    public var bar: Bar
    @ObservationIgnored private let app: AppModel

    public init(app: AppModel) {
        self.app = app
        (minutes, bar) = (app.settings.minutes, app.settings.bar)
    }

    public func next() { page = Page(rawValue: page.rawValue + 1) ?? .result }
    public func back() { page = Page(rawValue: page.rawValue - 1) ?? .idea }
    public var canGoBack: Bool { page != .idea && page.rawValue < Page.testing.rawValue }

    /// Leaves for the app, with or without the Level test.
    public func finish() {
        var settings = app.settings
        (settings.minutes, settings.bar, settings.hasFinishedOnboarding) = (minutes, bar, true)
        app.change(settings)
    }
}
