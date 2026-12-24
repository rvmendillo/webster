import Charts
import LacunaKit
import SwiftUI

/// The fourth tab: how far the user has come.
struct ProgressScreen: View {
    @State private var model: ProgressModel
    @State private var isShowingSettings = false
    let app: AppModel

    init(app: AppModel) {
        self.app = app
        _model = State(initialValue: ProgressModel(app: app))
    }

    var body: some View {
        ScrollView {
            if let page = model.page {
                SideBySide {
                    VStack(alignment: .leading, spacing: 20) {
                        known(page)
                        pace(page)
                        letters(page)
                    }
                } second: {
                    VStack(alignment: .leading, spacing: 20) {
                        if let comparison = page.comparison { ComparisonView(comparison: comparison) }
                        scores(page)
                        subjects(page)
                        results
                    }
                }
                .padding()
            } else {
                ProgressView("Counting").controlSize(.large).frame(maxWidth: .infinity, minHeight: 320)
            }
        }
        .paper()
        .navigationTitle("Progress")
        .settingsButton($isShowingSettings, app: app)
        .task(id: app.learner.edition) { await model.update() }
    }

    private func known(_ page: ProgressModel.Page) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Heading("Your level, of all words")
            if page.comparison == nil {
                Text("Take the Level test to see this.").foregroundStyle(Color.brand(.quiet))
            } else {
                Text("\(page.grade) of 100").font(.system(size: 56, weight: .bold, design: .serif)).minimumScaleFactor(0.5).lineLimit(1).accessibilityIdentifier("share")
                Text("About \(number(about(page.known.known))) of \(number(page.known.total)) word families, between \(number(about(page.known.low))) and \(number(about(page.known.high))).").foregroundStyle(Color.brand(.quiet))
                Text("Asked so far: \(number(page.tested)). Proven: \(number(page.proven)). Tests ask words that you were never asked first, and level 100 needs proof of all \(number(page.known.total)).")
                    .font(.footnote).foregroundStyle(Color.brand(.quiet)).accessibilityIdentifier("coverage")
                if model.days.count > 1 { LevelChart(days: model.days) }
            }
            Divider()
            HStack(alignment: .top) {
                figure(page.mastered, "mastered")
                figure(page.learning, "learning")
                figure(page.streak, page.streak == 1 ? "day in a row" : "days in a row")
            }
        }
        .foregroundStyle(Color.brand(.ink))
        .card()
    }

    private func figure(_ value: Int, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(number(value)).font(.serif(.title2, .bold)).monospacedDigit()
            Text(text).font(.footnote).foregroundStyle(Color.brand(.quiet))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func pace(_ page: ProgressModel.Page) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Heading("When you will finish")
            ForEach(page.paces) { pace in
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(count(pace.minutes, "minute")) a day" + (pace.minutes == model.minutes ? ", your choice" : "")).font(.headline)
                    Text(pace.forecast.wording(app.now, calendar: app.learner.calendar)).font(.subheadline).foregroundStyle(Color.brand(.quiet))
                }
                .accessibilityElement(children: .combine)
            }
        }
        .foregroundStyle(Color.brand(.ink))
        .card()
    }

    private func letters(_ page: ProgressModel.Page) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Heading("Your list from A to Z")
            Text("The share that is known, assumed known or mastered.").font(.footnote).foregroundStyle(Color.brand(.quiet))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 16)], spacing: 10) {
                ForEach(page.letters) { letter in
                    HStack(spacing: 8) {
                        Text(letter.id).font(.serif(.body, .bold)).frame(minWidth: 20).accessibilityHidden(true)
                        GapBar(value: letter.share, label: "Letter \(letter.id)")
                        Text(percent(letter.share).replacing("less than ", with: "<").replacing("more than ", with: ">")).font(.caption).monospacedDigit().foregroundStyle(Color.brand(.quiet)).accessibilityHidden(true)
                    }
                }
            }
        }
        .foregroundStyle(Color.brand(.ink))
        .card()
    }

    @ViewBuilder private func scores(_ page: ProgressModel.Page) -> some View {
        if !page.scores.isEmpty {
            bars("Right answers by kind of question", page.scores.map { ($0.kind.title, $0.score.share, "\(number($0.score.right)) of \(number($0.score.asked))") })
        }
    }

    @ViewBuilder private func subjects(_ page: ProgressModel.Page) -> some View {
        if page.comparison != nil { bars("Words you know by subject", page.subjects.sorted { $0.share > $1.share }.map { ($0.name, $0.share, percent($0.share)) }) }
    }

    private func bars(_ title: String, _ rows: [(name: String, share: Double, text: String)]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Heading(title)
            ForEach(rows, id: \.name) { row in
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(row.name)
                        Spacer(minLength: 8)
                        Text(row.text).monospacedDigit().foregroundStyle(Color.brand(.quiet))
                    }
                    .font(.subheadline)
                    .accessibilityHidden(true)
                    GapBar(value: row.share, label: row.name)
                }
            }
        }
        .foregroundStyle(Color.brand(.ink))
        .card()
    }

    @ViewBuilder private var results: some View {
        if !model.results.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Heading("Your last tests")
                ForEach(model.results.prefix(12)) { result in
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading) {
                            Text(result.title)
                            Text(result.date, format: .dateTime.day().month().year()).font(.footnote).foregroundStyle(Color.brand(.quiet))
                        }
                        Spacer(minLength: 8)
                        Text(result.wording).monospacedDigit().multilineTextAlignment(.trailing)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .foregroundStyle(Color.brand(.ink))
            .card()
        }
    }
}

/// The estimate over time, with the range that holds the truth nine times out of ten.
struct LevelChart: View {
    let days: [DayNote]

    var body: some View {
        Chart(days) { day in
            AreaMark(x: .value("Day", day.day), yStart: .value("Low", day.low), yEnd: .value("High", day.high)).foregroundStyle(Color.brand(.marigold).opacity(0.3))
            LineMark(x: .value("Day", day.day), y: .value("Known", day.known)).foregroundStyle(Color.brand(.ink)).lineStyle(StrokeStyle(lineWidth: 2.5))
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .frame(height: 180)
        .accessibilityElement()
        .accessibilityLabel("Word families you know, over time")
        .accessibilityValue(summary)
    }

    private var summary: String {
        guard let first = days.first, let last = days.last else { return "" }
        return "From \(number(about(first.known))) to \(number(about(last.known))) in \(count(days.count, "day")) of use"
    }
}
