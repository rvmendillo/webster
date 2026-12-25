import LacunaKit
import SwiftUI

/// Pairs: words on one side, meanings on the other. Tap one of each, or drag a word onto its meaning.
struct PairsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var model: PairsModel
    @State private var isStudying = false
    let app: AppModel

    init(app: AppModel) {
        self.app = app
        _model = State(initialValue: PairsModel(app: app))
    }

    var body: some View {
        Stage(title: "Pairs", progress: model.screen == .playing ? Double(model.found.count) / Double(PairsModel.size) : nil, question: nil) {
            switch model.screen {
            case .preparing: ProgressView("Shuffling").controlSize(.large).task { await model.start() }
            case .playing: board
            case .nothing: ContentUnavailableView("Nothing to play with", systemImage: "tray", description: Text("Switch on a set of words in Settings."))
            case .result(let outcome): result(outcome)
            }
        }
        .environment(app)
    }

    private var board: some View {
        ScrollView {
            let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 20)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
            layout {
                VStack(spacing: 10) { ForEach(Array(model.words.enumerated()), id: \.element.id) { place, card in tile(card, "pair-word-\(place)") } }.frame(maxWidth: textSize.isAccessibilitySize ? .infinity : 190)
                VStack(spacing: 10) { ForEach(Array(model.meanings.enumerated()), id: \.element.id) { place, card in tile(card, "pair-meaning-\(place)") } }
            }
            .padding()
            .readable(860)
        }
        .gentle(model.found)
        .sensoryFeedback(.success, trigger: model.found.count) { $1 > $0 }
        .sensoryFeedback(.error, trigger: model.misses) { $1 > $0 }
    }

    private func tile(_ card: PairsModel.Card, _ id: String) -> some View {
        let isChosen = model.chosen == card, isFound = model.found.contains(card.word), isWrong = model.wrong.contains(card.id)
        return Button { model.tap(card) } label: {
            Text(card.isWord ? AttributedString(card.text) : Spoken.gaps(card.text))
                .font(card.isWord ? .serif(.headline) : .subheadline)
                .multilineTextAlignment(card.isWord ? .center : .leading)
                .minimumScaleFactor(0.7)
                .padding(12)
                .frame(maxWidth: .infinity, minHeight: 56, alignment: card.isWord ? .center : .leading)
                .foregroundStyle(Color.brand(isChosen ? .onMarigold : isFound ? .quiet : .ink))
                .background(Color.brand(isChosen ? .marigold : isFound ? .line : .card), in: .rect(cornerRadius: 16))
                .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Color.brand(isWrong ? .wrong : .line), lineWidth: isWrong ? 2.5 : 1.5) }
                .contentShape(.rect(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .allowsHitTesting(!isFound)
        .shake(isWrong ? model.misses : 0)
        .modifier(PairDrag(card: card, model: model))
        .accessibilityLabel(Spoken.aloud(card.text))
        .accessibilityValue(isFound ? "Found" : isWrong ? "Not a pair" : "")
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityIdentifier(identifier(card, id))
    }

    private func identifier(_ card: PairsModel.Card, _ id: String) -> String {
        #if UITESTS
        return card.isWord ? "pair-word-\(card.id)" : "pair-meaning-\(card.id - PairsModel.size)" // the same number for both cards of a pair
        #else
        return id
        #endif
    }

    private func result(_ outcome: PairsModel.Outcome) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(number(Int(outcome.seconds.rounded()))) seconds").font(.serif(.largeTitle, .bold)).foregroundStyle(Color.brand(.ink)).accessibilityIdentifier("score")
                    Text(outcome.misses == 0 ? "All six at the first try." : "\(count(outcome.misses, "wrong pair")) on the way.")
                    Text(outcome.best.map { outcome.isBest ? "Your fastest game. Before it was \(number(Int($0.rounded()))) seconds." : "Your fastest is \(number(Int($0.rounded()))) seconds." } ?? "Your first game. Beat it.").foregroundStyle(Color.brand(.quiet))
                }
                WordChips(title: "Words to look at", words: outcome.missed, app: app)
                Button("Play again") { Task { await model.start() } }.buttonStyle(MainButton()).accessibilityIdentifier("again")
                if !outcome.missed.isEmpty {
                    Button("Study these words") {
                        app.study(outcome.missed)
                        isStudying = true
                    }
                    .buttonStyle(QuietButton())
                }
                Button("Done") { dismiss() }.buttonStyle(QuietButton()).accessibilityIdentifier("done")
            }
            .foregroundStyle(Color.brand(.ink))
            .padding()
            .readable()
        }
        .fullScreenCover(isPresented: $isStudying, onDismiss: { dismiss() }) { SessionView(app: app) }
    }
}

/// A word can be dragged onto a meaning, and a meaning onto a word.
private struct PairDrag: ViewModifier {
    let card: PairsModel.Card
    let model: PairsModel

    func body(content: Content) -> some View {
        content.draggable(String(card.id)).dropDestination(for: String.self) { dropped, _ in
            guard let id = dropped.first.flatMap(Int.init), let other = (model.words + model.meanings).first(where: { $0.id == id }), other.isWord != card.isWord else { return false }
            if model.chosen != other { model.tap(other) }
            model.tap(card)
            return true
        }
    }
}
