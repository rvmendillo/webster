import LacunaKit
import SwiftUI

/// Quick Sort: one word, two buttons.
struct QuickSortView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model: QuickSortModel
    @State private var isStudying = false
    /// How far the card is dragged.
    @GestureState(resetTransaction: Transaction(animation: .snappy)) private var pull = 0.0
    @Environment(\.accessibilityReduceMotion) private var isStill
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
        // a phone on its side, or very large text, has no room for all of it at once
        ViewThatFits(in: .vertical) {
            sorting(word)
            ScrollView { sorting(word) }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { Button("Undo", systemImage: "arrow.uturn.backward") { model.undo() }.disabled(!model.canUndo).accessibilityIdentifier("undo") }
        }
        .sensoryFeedback(.selection, trigger: model.done)
    }

    private func sorting(_ word: String) -> some View {
        VStack(spacing: 20) {
            Spacer(minLength: 0)
            card(word).id(model.done)
            Text("Do you know what it means? Drag the card right if you do, left if you do not. Some words are made up.").foregroundStyle(Color.brand(.quiet)).multilineTextAlignment(.center)
            Spacer(minLength: 0)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) { buttons }.frame(minWidth: 320)
                VStack(spacing: 14) { buttons }
            }
            .readable(560)
        }
        .padding()
    }

    /// The word on a card that can be thrown to one side. The buttons do the same.
    private func card(_ word: String) -> some View {
        let isKnown = pull > 0, strength = min(1, abs(pull) / Self.far)
        return Text(word).font(.system(size: 52, weight: .bold, design: .serif)).minimumScaleFactor(0.4).lineLimit(1).foregroundStyle(Color.brand(.ink)).padding(.horizontal, 24)
            .accessibilityIdentifier("headword")
            .frame(maxWidth: .infinity, minHeight: 110, idealHeight: 220, maxHeight: 260)
            .background(Color.brand(.card), in: .rect(cornerRadius: 28))
            .overlay { RoundedRectangle(cornerRadius: 28).strokeBorder(Color.brand(strength < 0.2 ? .line : isKnown ? .right : .wrong), lineWidth: 1.5 + 2 * strength) }
            .overlay(alignment: isKnown ? .topLeading : .topTrailing) {
                Label(isKnown ? "I know it" : "I don't know it", systemImage: isKnown ? "checkmark.circle.fill" : "questionmark.circle.fill")
                    .font(.headline).foregroundStyle(Color.brand(isKnown ? .right : .wrong)).padding(16).opacity(strength).accessibilityHidden(true)
            }
            .rotationEffect(.degrees(isStill ? 0 : pull / 22))
            .offset(x: pull)
            .gesture(DragGesture(minimumDistance: 12).updating($pull) { drag, pull, _ in pull = drag.translation.width }.onEnded { drag in
                // far enough, or thrown
                guard abs(drag.translation.width) > Self.far || abs(drag.predictedEndTranslation.width) > 3 * Self.far else { return }
                withAnimation(isStill ? nil : .snappy) { model.sort(known: drag.translation.width > 0) }
            })
            .sensoryFeedback(.impact(weight: .light), trigger: strength == 1) { $1 && !$0 }
            .transition(isStill ? .opacity : .scale(scale: 0.9).combined(with: .opacity))
            .readable(560)
    }

    private static let far = 110.0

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
