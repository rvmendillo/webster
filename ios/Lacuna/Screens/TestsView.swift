import LacunaKit
import SwiftUI

/// The second tab: the sixteen tests, and a game.
struct TestsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var open: Test?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                ForEach(Test.Group.allCases) { group in
                    VStack(alignment: .leading, spacing: 12) {
                        Text(group.title).font(.serif(.title2)).foregroundStyle(Color.brand(.ink)).accessibilityAddTraits(.isHeader)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: textSize.isAccessibilitySize ? 340 : 280), spacing: 12, alignment: .top)], spacing: 12) {
                            ForEach(group.tests) { test in
                                Button { open = test } label: { TestCard(test: test, last: app.lastResult(of: test)) }.buttonStyle(.plain).accessibilityIdentifier("test-\(test.rawValue)")
                            }
                        }
                    }
                }
            }
            .padding()
            .readable(1080)
        }
        .paper()
        .navigationTitle("Tests")
        .fullScreenCover(item: $open) { test in
            switch test {
            case .level: LevelTestView(app: app)
            case .quickSort: QuickSortView(app: app)
            case .pairs: PairsView(app: app)
            default: TestView(test: test, app: app)
            }
        }
    }
}

struct TestCard: View {
    @ScaledMetric(relativeTo: .title2) private var iconWidth = 34
    let test: Test
    let last: TestResult?

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: test.symbol).font(.title2).foregroundStyle(Color.brand(.amber)).frame(width: iconWidth).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(test.title).font(.headline).foregroundStyle(Color.brand(.ink))
                Text(test.summary).font(.subheadline).foregroundStyle(Color.brand(.quiet)).multilineTextAlignment(.leading)
                Text(last.map { "Last time: \($0.wording)" } ?? test.length).font(.footnote.weight(.medium)).foregroundStyle(Color.brand(last == nil ? .quiet : .amber))
            }
        }
        .card()
        .contentShape(.rect(cornerRadius: 20))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

extension Test {
    var symbol: String {
        switch self {
        case .level: "gauge.with.dots.needle.50percent"
        case .quickSort: "rectangle.stack"
        case .audit: "dice"
        case .pairs: "square.on.square.dashed"
        case .field: "leaf"
        case .meaning: "text.quote"
        case .reverse: "arrow.uturn.left"
        case .synonym: "equal.circle"
        case .opposite: "arrow.left.arrow.right"
        case .oddOneOut: "circle.grid.2x2"
        case .wordParts: "puzzlepiece"
        case .recall: "pencil.line"
        case .dictation: "ear"
        case .fillTheGap: "rectangle.dashed"
        case .whichMeaning: "arrow.triangle.branch"
        case .rightUse: "checkmark.bubble"
        case .passage: "doc.text"
        }
    }
}

/// A test of questions: what to ask, the questions, the result.
struct TestView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model: TestModel
    @State private var subjects: [Subject] = []
    let app: AppModel

    init(test: Test, app: AppModel) {
        self.app = app
        _model = State(initialValue: TestModel(test, app: app))
    }

    var body: some View {
        Stage(title: title, progress: isAsking ? Double(model.number - 1) / Double(max(1, model.count)) : nil, question: isAsking ? "Leave this test?" : nil) {
            switch model.screen {
            case .setup: setup
            case .preparing: ProgressView("Choosing words").controlSize(.large)
            case .question(let question): QuestionView(question: question, app: app) { model.next() }.id(ObjectIdentifier(question))
            case .result(let outcome): ResultView(outcome: outcome, app: app) { dismiss() }
            case .nothing(let why):
                ContentUnavailableView {
                    Label("Nothing to ask", systemImage: "tray")
                } description: {
                    Text(why)
                } actions: {
                    Button("Close") { dismiss() }.buttonStyle(QuietButton()).frame(maxWidth: 280)
                }
            }
        }
        .environment(app)
    }

    private var isAsking: Bool { if case .question = model.screen { true } else { false } }
    private var title: String { isAsking ? "\(model.number) of \(model.count)" : model.test.title }

    private var setup: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: model.test.symbol).font(.largeTitle).foregroundStyle(Color.brand(.amber)).accessibilityHidden(true)
                    Text(model.test.title).font(.serif(.largeTitle, .bold)).foregroundStyle(Color.brand(.ink))
                    Text(model.test.summary).font(.title3).foregroundStyle(Color.brand(.quiet))
                }
                if model.test == .field { subjectChoice }
                if model.test.kind != nil {
                    Choice(title: "Words", options: TestModel.Words.allCases, label: \.title, chosen: $model.words)
                    Choice(title: model.test == .passage ? "Passages" : "Questions", options: model.test.lengths.map(Length.init), label: \.label, chosen: Binding { Length(id: model.length) } set: { model.length = $0.id })
                }
                Button("Start") { Task { await model.start() } }.buttonStyle(MainButton()).disabled(model.test == .field && model.field == nil).accessibilityIdentifier("start")
            }
            .padding()
            .readable()
        }
    }

    private struct Length: Identifiable, Hashable {
        let id: Int
        var label: String { "\(id)" }
    }

    @ViewBuilder private var subjectChoice: some View {
        if subjects.isEmpty {
            ProgressView().task {
                let (learner, bank) = (app.learner, app.bank)
                subjects = await Task.detached { learner.subjects(bank) }.value
            }
        } else {
            Choice(title: "Subject", options: subjects, label: \.name, chosen: Binding { subjects.first { $0.id == model.field } ?? .none } set: { model.field = $0?.id })
        }
    }
}

/// One of a few options, as rows to tap. Long texts and large sizes have room.
struct Choice<Option: Identifiable & Equatable>: View {
    let title: String
    let options: [Option]
    let label: KeyPath<Option, String>
    @Binding var chosen: Option?

    init(title: String, options: [Option], label: KeyPath<Option, String>, chosen: Binding<Option?>) {
        (self.title, self.options, self.label) = (title, options, label)
        _chosen = chosen
    }

    init(title: String, options: [Option], label: KeyPath<Option, String>, chosen: Binding<Option>) {
        self.init(title: title, options: options, label: label, chosen: Binding<Option?> { chosen.wrappedValue } set: { if let new = $0 { chosen.wrappedValue = new } })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Heading(title)
            Flow {
                ForEach(options) { option in
                    let isChosen = option == chosen
                    Button { chosen = option } label: {
                        Text(option[keyPath: label])
                            .font(.body.weight(isChosen ? .semibold : .regular))
                            .padding(.horizontal, 16)
                            .frame(minHeight: 46)
                            .foregroundStyle(Color.brand(isChosen ? .onMarigold : .ink))
                            .background(Color.brand(isChosen ? .marigold : .card), in: .rect(cornerRadius: 14))
                            .overlay { if !isChosen { RoundedRectangle(cornerRadius: 14).strokeBorder(Color.brand(.line), lineWidth: 1.5) } }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isChosen ? .isSelected : [])
                }
            }
        }
    }
}

/// The end of a test.
struct ResultView: View {
    let outcome: TestModel.Outcome
    let app: AppModel
    let done: () -> Void
    @State private var isStudying = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(outcome.right) of \(outcome.asked)").font(.system(size: 64, weight: .bold, design: .serif)).minimumScaleFactor(0.5).foregroundStyle(Color.brand(.ink)).accessibilityIdentifier("score")
                    GapBar(value: outcome.share, label: "Right answers")
                    Text("In \(count(max(1, Int((outcome.seconds / 60).rounded())), "minute"))").foregroundStyle(Color.brand(.quiet))
                }
                if let conclusion = outcome.conclusion { Text(conclusion).font(.title3).foregroundStyle(Color.brand(.ink)).card().accessibilityIdentifier("conclusion") }
                WordChips(title: "Words to look at", words: Array(NSOrderedSet(array: outcome.missed)) as? [WordID] ?? outcome.missed, app: app)
                if !outcome.missed.isEmpty {
                    Button("Study these words") {
                        app.study(outcome.missed)
                        isStudying = true
                    }
                    .buttonStyle(MainButton())
                    .accessibilityIdentifier("study-missed")
                }
                Button("Done", action: done).buttonStyle(QuietButton()).accessibilityIdentifier("done")
            }
            .padding()
            .readable()
        }
        .fullScreenCover(isPresented: $isStudying, onDismiss: done) { SessionView(app: app) }
    }
}
