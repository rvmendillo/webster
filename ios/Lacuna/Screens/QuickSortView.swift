import LacunaKit
import SwiftUI

/// Quick Sort: one word, two buttons.
struct QuickSortView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model: QuickSortModel
    @State private var isStudying = false
    let app: AppModel

    init(app: AppModel) {
        self.app = app
        _model = State(initialValue: QuickSortModel(app: app))
    }

    var body: some View {
        Stage(title: isAsking ? "\(model.done + 1) of \(model.count)" : "Quick Sort", progress: isAsking ? Double(model.done) / Double(max(1, model.count)) : nil, question: nil, onLeave: { if isAsking { model.stop() } }) {
            switch model.screen {
            case .preparing: ProgressView("Choosing words").controlSize(.large).task { await model.start() }
            case .word(let word): asking(word)
            case .result(let outcome): result(outcome)
            }
        }
        .environment(app)
    }

    private var isAsking: Bool { if case .word = model.screen { true } else { false } }

    private func asking(_ word: String) -> some View {
        VStack(spacing: 24) {
            Spacer(minLength: 0)
            Text(word).font(.system(size: 52, weight: .bold, design: .serif)).minimumScaleFactor(0.4).lineLimit(1).foregroundStyle(Color.brand(.ink)).padding(.horizontal).accessibilityIdentifier("headword")
            Text("Do you know what it means? Some words are made up.").foregroundStyle(Color.brand(.quiet)).multilineTextAlignment(.center)
            Spacer(minLength: 0)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) { buttons }.frame(minWidth: 320)
                VStack(spacing: 14) { buttons }
            }
            .readable(560)
        }
        .padding()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { Button("Undo", systemImage: "arrow.uturn.backward") { model.undo() }.disabled(!model.canUndo).accessibilityIdentifier("undo") }
        }
        .sensoryFeedback(.selection, trigger: model.done)
    }

    @ViewBuilder private var buttons: some View {
        Button("I don't know it") { model.sort(known: false) }.buttonStyle(QuietButton()).keyboardShortcut(.leftArrow, modifiers: []).accessibilityIdentifier("unknown")
        Button("I know it") { model.sort(known: true) }.buttonStyle(MainButton()).keyboardShortcut(.rightArrow, modifiers: []).accessibilityIdentifier("known")
    }

    private func result(_ outcome: QuickSortModel.Outcome) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("\(number(outcome.known)) known, \(number(outcome.unknown)) to learn").font(.serif(.title, .bold)).foregroundStyle(Color.brand(.ink)).accessibilityIdentifier("score")
                if outcome.madeUpAsked > 0 {
                    Text(outcome.madeUpClaimed == 0 ? "You claimed none of the \(outcome.madeUpAsked) made-up words." : "You claimed \(outcome.madeUpClaimed) of the \(outcome.madeUpAsked) made-up words, so more of the others will be checked.")
                        .foregroundStyle(Color.brand(.quiet))
                }
                WordChips(title: "To learn", words: outcome.gaps, app: app)
                if !outcome.gaps.isEmpty {
                    Button("Study these words") {
                        app.study(outcome.gaps)
                        isStudying = true
                    }
                    .buttonStyle(MainButton())
                }
                Button("Done") { dismiss() }.buttonStyle(QuietButton()).accessibilityIdentifier("done")
            }
            .padding()
            .readable()
        }
        .fullScreenCover(isPresented: $isStudying, onDismiss: { dismiss() }) { SessionView(app: app) }
    }
}
