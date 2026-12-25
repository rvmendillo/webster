import LacunaKit
import SwiftUI

/// The first tab: where the user stands, and one button that starts the right thing.
struct TodayView: View {
    enum Cover: String, Identifiable {
        case session, levelTest
        var id: String { rawValue }
    }

    @Environment(AppModel.self) private var app
    @State private var cover: Cover?
    @State private var isShowingSettings = false

    var body: some View {
        ScrollView {
            if let today = app.today, let overview = app.overview {
                SideBySide {
                    VStack(alignment: .leading, spacing: 20) {
                        plan(today)
                        if let word = today.word { WordOfTheDayCard(word: word, app: app).id(word.word) }
                        if today.action != .takeLevelTest { finish(today, overview) }
                    }
                } second: {
                    KnownCard(today: today, funnel: overview.funnel, hasLevel: today.action != .takeLevelTest || app.learner.level.answers > 0)
                }
                .padding()
            } else {
                ProgressView("Working out your day").controlSize(.large).frame(maxWidth: .infinity, minHeight: 320)
            }
        }
        .paper()
        .navigationTitle("Today")
        .settingsButton($isShowingSettings, app: app)
        .task(id: app.learner.edition) { await app.refresh() }
        .fullScreenCover(item: $cover, onDismiss: { Task { await app.refresh() } }) { cover in
            switch cover {
            case .session: SessionView(app: app)
            case .levelTest: LevelTestView(app: app)
            }
        }
        .wordPages()
    }

    private func plan(_ today: Today) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Heading("Your plan")
            Text(today.plan).font(.title3).foregroundStyle(Color.brand(.ink)).accessibilityIdentifier("plan")
            Button(today.button) {
                switch today.action {
                case .takeLevelTest: cover = .levelTest
                case .start:
                    app.startSession()
                    cover = .session
                case .goOn: cover = .session
                case .nothing: break
                }
            }
            .buttonStyle(MainButton())
            .disabled(today.action == .nothing)
            .accessibilityIdentifier("main-button")
            if today.action == .takeLevelTest {
                Button("Start without it") {
                    app.startSession()
                    cover = .session
                }
                .buttonStyle(QuietButton())
            }
        }
        .card()
    }

    private func finish(_ today: Today, _ overview: Overview) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Heading("Where this leads")
            Text(today.finish)
            if overview.streak > 0 {
                Label("\(count(overview.streak, "day")) in a row, \(count(overview.answersToday, "answer")) today", systemImage: "flame").foregroundStyle(Color.brand(.amber))
            }
        }
        .foregroundStyle(Color.brand(.ink))
        .card()
    }
}

extension View {
    /// The gear that opens Settings.
    func settingsButton(_ isShowing: Binding<Bool>, app: AppModel) -> some View {
        toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Settings", systemImage: "gearshape") { isShowing.wrappedValue = true }.accessibilityIdentifier("settings")
            }
        }
        .sheet(isPresented: isShowing) { SettingsView(app: app).environment(app) }
    }
}

/// A word to guess. The user says first whether they know it, because after its meaning was shown a question about it would prove nothing.
struct WordOfTheDayCard: View {
    let word: WordOfTheDay
    let app: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Heading("Word of the day")
            Text(app.lexicon.text(word.word)).font(.serif(.title, .bold)).minimumScaleFactor(0.6).accessibilityIdentifier("word-of-the-day")
            if let claim = word.claim {
                Text(Spoken.gaps(word.meaning)).accessibilityLabel(Spoken.aloud(word.meaning)).accessibilityIdentifier("day-meaning")
                NavigationLink(value: WordRoute(id: word.word, app: app)) { Label("See “\(app.lexicon.text(word.word))”", systemImage: "character.book.closed").frame(minHeight: 44) }
                if claim {
                    Button("That is not what I thought") { app.claim(word.word, false) }.buttonStyle(QuietButton()).accessibilityIdentifier("day-wrong")
                } else {
                    Text("It is on your list, and comes with a lesson.").font(.footnote).foregroundStyle(Color.brand(.quiet))
                }
            } else {
                Text("Do you know what it means?").foregroundStyle(Color.brand(.quiet))
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { answers }.frame(minWidth: 300)
                    VStack(spacing: 10) { answers }
                }
            }
        }
        .foregroundStyle(Color.brand(.ink))
        .card()
        .gentle(word.claim)
        .sensoryFeedback(.selection, trigger: word.claim)
    }

    @ViewBuilder private var answers: some View {
        Button("I don't know it") { app.claim(word.word, false) }.buttonStyle(QuietButton()).accessibilityIdentifier("uncover")
        Button("I know it") { app.claim(word.word, true) }.buttonStyle(QuietButton()).accessibilityIdentifier("day-known")
    }
}

/// How the dictionary shrinks to what is left.
struct KnownCard: View {
    let today: Today
    let funnel: Funnel
    let hasLevel: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Heading("Your level, of all words")
            if hasLevel {
                VStack(alignment: .leading, spacing: 2) {
                    Text(today.level).font(.serif(.title, .bold)).foregroundStyle(Color.brand(.ink)).accessibilityIdentifier("grade")
                    Text("\(today.known) word families").font(.headline).foregroundStyle(Color.brand(.ink)).accessibilityIdentifier("known")
                    Text(today.knownRange).font(.subheadline).foregroundStyle(Color.brand(.quiet))
                }
            } else {
                Text("The Level test will tell you, in about ten minutes.").foregroundStyle(Color.brand(.quiet))
            }
            Divider()
            Heading("Your list")
            row("Words in your sets", funnel.words)
            row("Word families", funnel.families)
            row("Known or assumed known", -funnel.alreadyKnown)
            row("Learning", -funnel[.learning])
            row("Mastered", -funnel[.mastered])
            row("Skipped", -funnel[.skipped])
            Divider()
            HStack {
                Text("Left to check or learn").font(.headline)
                Spacer(minLength: 12)
                Text(number(funnel.left)).font(.serif(.title3)).monospacedDigit().accessibilityIdentifier("left")
            }
            .foregroundStyle(Color.brand(.ink))
            .accessibilityElement(children: .combine)
        }
        .card()
    }

    @ViewBuilder private func row(_ text: String, _ value: Int) -> some View {
        if value != 0 {
            HStack {
                Text(text).foregroundStyle(Color.brand(.quiet))
                Spacer(minLength: 12)
                Text(value < 0 ? "− \(number(-value))" : number(value)).monospacedDigit().foregroundStyle(Color.brand(.ink))
            }
            .accessibilityElement(children: .combine)
        }
    }
}
