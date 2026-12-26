import LacunaKit
import SwiftUI

/// The Level test, on its own or inside the first minutes with the app.
struct LevelTestView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model: LevelTestModel
    let app: AppModel

    init(app: AppModel) {
        self.app = app
        _model = State(initialValue: LevelTestModel(app: app))
    }

    var body: some View {
        Stage(title: model.place.isEmpty ? "Level test" : model.place, progress: isAsking ? model.progress : nil, question: isAsking ? "Leave the Level test?" : nil) {
            VStack(spacing: 0) {
                if isAsking, let level = model.level { LiveLevel(level: level, momentum: model.momentum).padding(.horizontal) }
                LevelTestContent(model: model, app: app) { dismiss() }.frame(maxHeight: .infinity)
            }
        }
        .environment(app)
    }

    private var isAsking: Bool {
        switch model.screen {
        case .page, .sentences, .question: true
        default: false
        }
    }
}

struct LevelTestContent: View {
    @Bindable var model: LevelTestModel
    let app: AppModel
    let done: () -> Void

    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.verticalSizeClass) private var height
    /// The page whose button may be tapped. A double tap on one page must not say "none of these" about the next.
    @State private var ready = ""

    var body: some View {
        switch model.screen {
        case .setup: setup
        case .preparing: ProgressView("One moment").controlSize(.large)
        case .page(let words): page { wordButtons(words) }.id(model.place)
        case .sentences(let sentences): page { sentenceButtons(sentences) }.id(model.place)
        case .question(let question): QuestionView(question: question, app: app) { Task { await model.next() } }.id(ObjectIdentifier(question))
        case .result(let result): LevelResultView(model: model, result: result, app: app, done: done)
        }
    }

    private var setup: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("How many words do you know?").font(.serif(.largeTitle, .bold)).foregroundStyle(Color.brand(.ink))
                Text("The words come from the whole dictionary, old and rare ones too. First come pages of words, and you say which ones you know: only those whose meaning you could tell, because some are made up. Then you answer questions. A right answer brings a harder word, a wrong one an easier word.").foregroundStyle(Color.brand(.quiet))
                ForEach(LevelTest.Length.allCases) { length in
                    let isChosen = length == model.length
                    Button { model.length = length } label: {
                        HStack(alignment: .top, spacing: 14) {
                            Image(systemName: isChosen ? "largecircle.fill.circle" : "circle").font(.title3).foregroundStyle(Color.brand(isChosen ? .amber : .quiet)).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(length.title).font(.headline)
                                Text(length.summary).font(.subheadline).foregroundStyle(Color.brand(.quiet)).multilineTextAlignment(.leading)
                            }
                        }
                        .foregroundStyle(Color.brand(.ink))
                        .card()
                        .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(Color.brand(isChosen ? .marigold : .line), lineWidth: isChosen ? 2.5 : 1.5) }
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
                    .accessibilityIdentifier("length-\(length.rawValue)")
                }
                Button("Start") { Task { await model.start() } }.buttonStyle(MainButton()).accessibilityIdentifier("start")
            }
            .padding()
            .readable()
        }
    }

    /// With large text on a phone on its side, a button that keeps its place would leave no room for the words. It comes after them then.
    private var isLow: Bool { height == .compact && textSize.isAccessibilitySize }

    private var goOn: some View {
        Button(model.pageButton) { if ready == model.place { Task { await model.finishPage() } } }
            .buttonStyle(MainButton())
            .accessibilityIdentifier("next")
    }

    private func wordButtons(_ words: [String]) -> some View {
        Columns(least: textSize.isAccessibilitySize ? 260 : 148, space: 10) {
            ForEach(words.indices, id: \.self) { place in
                let isTapped = model.tapped.contains(place)
                Button { model.tap(place) } label: {
                    Text(words[place])
                        .font(.serif(.title3, .medium))
                        .minimumScaleFactor(0.6)
                        .lineLimit(2)
                        .padding(10)
                        .frame(maxWidth: .infinity, minHeight: 58)
                        .foregroundStyle(Color.brand(isTapped ? .onMarigold : .ink))
                        .background(Color.brand(isTapped ? .marigold : .card), in: .rect(cornerRadius: 16))
                        .overlay { if !isTapped { RoundedRectangle(cornerRadius: 16).strokeBorder(Color.brand(.line), lineWidth: 1.5) } }
                        .contentShape(.rect(cornerRadius: 16))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isTapped ? .isSelected : [])
                .accessibilityIdentifier("word-\(place)")
            }
        }
    }

    /// Each sentence is one button, and its word is the marked one. What is tapped is not known.
    private func sentenceButtons(_ sentences: [LevelTest.Sentence]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("One word on each page is made up, even inside a real quotation.").font(.subheadline).foregroundStyle(Color.brand(.quiet))
            ForEach(sentences.indices, id: \.self) { place in
                let sentence = sentences[place], isTapped = model.tapped.contains(place)
                Button { model.tap(place) } label: {
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(marked(sentence, isTapped)).font(.serif(.body, .regular)).lineSpacing(4)
                            Text(sentence.credit).font(.caption).foregroundStyle(Color.brand(.quiet))
                        }
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: isTapped ? "questionmark.circle.fill" : "circle").font(.title3).foregroundStyle(Color.brand(isTapped ? .amber : .quiet))
                    }
                    .foregroundStyle(Color.brand(.ink))
                    .padding(14)
                    .background(Color.brand(.card), in: .rect(cornerRadius: 16))
                    .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Color.brand(isTapped ? .marigold : .line), lineWidth: isTapped ? 2.5 : 1.5) }
                    .contentShape(.rect(cornerRadius: 16))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(sentence.word). \(sentence.before)\(sentence.word)\(sentence.after)")
                .accessibilityValue(isTapped ? "I don't know it" : "I know it")
                .accessibilityIdentifier("sentence-\(place)")
            }
        }
    }

    private func marked(_ sentence: LevelTest.Sentence, _ isTapped: Bool) -> AttributedString {
        var word = AttributedString(sentence.word)
        word.swiftUI.font = .serif(.body, .bold)
        word.swiftUI.underlineStyle = isTapped ? Text.LineStyle(pattern: .dash) : Text.LineStyle.single
        word.swiftUI.foregroundColor = Color.brand(.amber)
        return AttributedString(sentence.before) + word + AttributedString(sentence.after)
    }

    private func page(@ViewBuilder _ buttons: () -> some View) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(model.pageTask).font(.serif(.title2)).foregroundStyle(Color.brand(.ink)).accessibilityAddTraits(.isHeader)
                buttons()
                if isLow { goOn }
            }
            .padding()
            .readable(900)
        }
        .safeAreaInset(edge: .bottom) {
            if !isLow { goOn.readable(480).padding().background(Color.brand(.paper).ignoresSafeArea()) }
        }
        .task(id: model.place) {
            try? await Task.sleep(for: .milliseconds(600))
            if !Task.isCancelled { ready = model.place }
        }
        .sensoryFeedback(.selection, trigger: model.tapped)
    }
}

/// The level while the questions go on. It moves with every answer.
struct LiveLevel: View {
    let level: Level
    let momentum: String?

    var body: some View {
        VStack(spacing: 2) {
            HStack {
                Text("Level so far").foregroundStyle(Color.brand(.quiet))
                Spacer(minLength: 12)
                Text(level.exactGrade).font(.serif(.headline, .bold)).monospacedDigit().contentTransition(.numericText()).foregroundStyle(Color.brand(.ink))
            }
            .font(.subheadline)
            RangeBar(low: level.low, middle: level.known, high: level.high, total: Double(level.total)).accessibilityHidden(true)
            // the line keeps its place when there is nothing to say
            Text(momentum ?? " ").font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(Color.brand(.amber)).frame(maxWidth: .infinity, alignment: .leading)
                .contentTransition(.numericText()).accessibilityIdentifier("momentum")
        }
        .gentle(level.known)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("live-level")
    }
}

/// How many words the user knows, how sure that is, and what is left.
struct LevelResultView: View {
    let model: LevelTestModel
    let result: LevelResult
    let app: AppModel
    let done: () -> Void

    var body: some View {
        ScrollView {
            SideBySide {
                VStack(alignment: .leading, spacing: 20) {
                    Text(result.headline).font(.serif(.title, .bold)).foregroundStyle(Color.brand(.ink)).accessibilityIdentifier("level-result")
                    Text(result.size).font(.title3)
                    RangeBar(low: result.level.low, middle: result.level.known, high: result.level.high, total: Double(result.level.total))
                    Text(result.range)
                    if let why = result.missedTop { Text(why).accessibilityIdentifier("missed-top") }
                    Text(LevelResult.top).font(.subheadline).foregroundStyle(Color.brand(.quiet))
                    if let comprehension = result.comprehension {
                        VStack(alignment: .leading, spacing: 8) {
                            Heading("What you understood")
                            Text(comprehension).accessibilityIdentifier("comprehension")
                        }
                        .card()
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Heading("Your list")
                        Text(result.gaps).font(.title3).accessibilityIdentifier("gaps")
                        Text(result.honesty).font(.subheadline).foregroundStyle(Color.brand(.quiet))
                    }
                    .card()
                    if model.canGoOn {
                        Button("Make it more exact: at least \(LevelTest.Length.full.fewest) questions") { Task { await model.goOn() } }.buttonStyle(QuietButton()).accessibilityIdentifier("go-on")
                    }
                    Button("Done", action: done).buttonStyle(MainButton()).accessibilityIdentifier("done")
                }
                .foregroundStyle(Color.brand(.ink))
            } second: {
                ComparisonView(comparison: result.comparison)
            }
            .padding()
        }
    }
}

/// The estimate on a line from no words to all, with the range that holds the truth nine times out of ten.
struct RangeBar: View {
    let low: Double, middle: Double, high: Double, total: Double

    var body: some View {
        GeometryReader { space in
            let place = { (x: Double) in space.size.width * x / max(1, total) }
            ZStack(alignment: .leading) {
                Capsule().fill(Color.brand(.line)).frame(height: 10)
                Capsule().fill(Color.brand(.marigold).opacity(0.55)).frame(width: max(10, place(high) - place(low)), height: 18).offset(x: place(low))
                Capsule().fill(Color.brand(.ink)).frame(width: 4, height: 28).offset(x: min(space.size.width - 4, max(0, place(middle) - 2)))
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 30)
        .accessibilityElement()
        .accessibilityLabel("Estimate")
        .accessibilityValue("\(percent(middle / max(1, total))) of the word families, between \(percent(low / max(1, total))) and \(percent(high / max(1, total)))")
    }
}

/// How the level compares with exams around the world and with native speakers.
struct ComparisonView: View {
    let comparison: Comparison

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 12) {
                Heading("How this compares")
                Text(comparison.level.label).font(.serif(.largeTitle, .bold)).accessibilityLabel("Level \(comparison.level.label)").accessibilityIdentifier("cefr")
                Text(comparison.headline)
                Text(Comparison.limits).font(.footnote).foregroundStyle(Color.brand(.quiet))
                ForEach(comparison.steps) { step in
                    HStack(spacing: 12) {
                        Text(step.level.label).font(.subheadline.weight(.semibold)).frame(width: 34, alignment: .leading).accessibilityHidden(true)
                        GapBar(value: step.share, label: "Words of level \(step.level.label) that you know")
                        Text(percent(step.share)).font(.footnote).monospacedDigit().foregroundStyle(Color.brand(.quiet)).accessibilityHidden(true)
                    }
                }
            }
            .card()
            VStack(alignment: .leading, spacing: 14) {
                Heading("Native speakers in the United States")
                ForEach(comparison.natives) { group in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(group.exam.name).font(.headline)
                        Text(group.wording)
                    }
                    .accessibilityElement(children: .combine)
                }
                if let first = comparison.natives.first { SourceLink(exam: first.exam) }
            }
            .card()
            .accessibilityIdentifier("natives")
            VStack(alignment: .leading, spacing: 16) {
                Heading("Exams and schools")
                ForEach(comparison.exams) { row in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: row.isReached ? "checkmark.circle.fill" : "circle.dashed").foregroundStyle(Color.brand(row.isReached ? .right : .quiet)).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(row.exam.name).font(.headline)
                            Text(row.exam.country).font(.subheadline).foregroundStyle(Color.brand(.quiet))
                            Text("\(row.wording) \(row.exam.note)").font(.subheadline)
                            SourceLink(exam: row.exam)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(row.isReached ? "Your vocabulary reaches it" : "Not reached yet")
                }
            }
            .card()
            .accessibilityIdentifier("exams")
        }
        .foregroundStyle(Color.brand(.ink))
    }
}

struct SourceLink: View {
    let exam: Exam
    var body: some View { if let url = URL(string: exam.source) { Link(destination: url) { Text("Source").font(.footnote).frame(minWidth: 44, minHeight: 44).contentShape(.rect) }.accessibilityLabel("Source for \(exam.name)") } }
}
