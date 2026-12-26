import LacunaKit
import SwiftUI

/// The first minutes: what the app does, how long to study, and the Level test.
struct OnboardingView: View {
    @State private var model: OnboardingModel
    @State private var test: LevelTestModel
    let app: AppModel

    init(app: AppModel) {
        self.app = app
        _model = State(initialValue: OnboardingModel(app: app))
        _test = State(initialValue: LevelTestModel(app: app))
    }

    var body: some View {
        NavigationStack {
            Group {
                switch model.page {
                case .idea:
                    page("Every word, once.", "A big dictionary has more than eighty thousand word families. You know many of them already. Lacuna finds the ones you do not know, and teaches you only those.") { Lockup() }
                case .gaps:
                    page("First, find the gaps.", "The Level test asks real questions that follow your answers, from all the words there are. Words you surely know leave your list at once, and Lacuna checks a few of them now and then.") { picture("rectangle.dashed") }
                case .mastery:
                    page("Then fill them.", "A word is mastered when you still know it three weeks after you learned it. Each word comes back just before you would forget it.") { picture("star.fill") }
                case .minutes: rules
                case .test: LevelTestContent(model: test, app: app, done: model.finish).safeAreaInset(edge: .top) { later }
                case .testing, .result: EmptyView()
                }
            }
            .paper()
            .toolbar {
                if model.canGoBack, !isTesting {
                    ToolbarItem(placement: .topBarLeading) { Button("Back", systemImage: "chevron.left") { model.back() } }
                }
            }
            .wordPages()
        }
    }

    private var isTesting: Bool { if case .setup = test.screen { false } else { true } }

    @ViewBuilder private var later: some View {
        if !isTesting {
            Button("Take it later") { model.finish() }.frame(minHeight: 44).accessibilityIdentifier("later")
        } else if !test.place.isEmpty, test.progress < 1 {
            VStack(spacing: 6) {
                Text(test.place).font(.subheadline).foregroundStyle(Color.brand(.quiet))
                GapBar(value: test.progress, label: "Done")
                if let level = test.level { LiveLevel(level: level, momentum: test.momentum) }
            }
            .padding(.horizontal)
        }
    }

    private func picture(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 88)).foregroundStyle(Color.brand(.marigold)).frame(maxWidth: .infinity, minHeight: 180).accessibilityHidden(true)
    }

    private func page(_ title: String, _ text: String, @ViewBuilder picture: () -> some View) -> some View {
        ScrollView {
            SideBySide { picture().frame(maxWidth: .infinity) } second: {
                VStack(alignment: .leading, spacing: 14) {
                    Text(title).font(.serif(.largeTitle, .bold)).accessibilityAddTraits(.isHeader)
                    Text(text).font(.title3).lineSpacing(3)
                }
                .foregroundStyle(Color.brand(.ink))
            }
            .padding(24)
        }
        .safeAreaInset(edge: .bottom) { goOn }
    }

    private var goOn: some View {
        Button("Continue") { model.next() }.buttonStyle(MainButton()).readable(480).padding().accessibilityIdentifier("next")
    }

    private var rules: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                Text("Your pace").font(.serif(.largeTitle, .bold)).foregroundStyle(Color.brand(.ink)).accessibilityAddTraits(.isHeader)
                Choice(title: "Minutes a day", options: Minutes.all, label: \.label, chosen: Binding { Minutes(id: model.minutes) } set: { model.minutes = $0.id })
                VStack(alignment: .leading, spacing: 10) {
                    Heading("A word is mastered when")
                    BarChoice(bar: $model.bar)
                }
                Text("You can change both at any time in Settings.").foregroundStyle(Color.brand(.quiet))
            }
            .padding(24)
            .readable()
        }
        .safeAreaInset(edge: .bottom) { goOn }
    }
}

struct Minutes: Identifiable, Hashable {
    let id: Int
    var label: String { "\(id)" }
    static let all = Settings.minuteChoices.map(Minutes.init)
}

/// What mastered means, as three cards.
struct BarChoice: View {
    @Binding var bar: Bar

    var body: some View {
        ForEach(Bar.allCases, id: \.self) { option in
            let isChosen = option == bar
            Button { bar = option } label: {
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: isChosen ? "largecircle.fill.circle" : "circle").font(.title3).foregroundStyle(Color.brand(isChosen ? .amber : .quiet)).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(option.title).font(.headline).foregroundStyle(Color.brand(.ink))
                        Text(option.explanation).font(.subheadline).foregroundStyle(Color.brand(.quiet)).multilineTextAlignment(.leading)
                    }
                }
                .card()
                .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(Color.brand(isChosen ? .marigold : .line), lineWidth: isChosen ? 2.5 : 1.5) }
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
        }
    }
}
