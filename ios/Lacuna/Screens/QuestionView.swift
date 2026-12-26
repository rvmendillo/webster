import LacunaKit
import SwiftUI

/// One question, from asking to what was right.
struct QuestionView: View {
    let question: QuestionModel
    let app: AppModel
    /// In a session: leave the word out, and "I can't listen now".
    var skip: (() -> Void)?
    var cannotListen: (() -> Void)?
    let next: () -> Void
    @AccessibilityFocusState private var isOnVerdict: Bool
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ScrollView {
            SideBySide {
                VStack(alignment: .leading, spacing: 14) {
                    Heading(question.question.kind.task)
                    PromptView(question: question)
                }
            } second: {
                VStack(alignment: .leading, spacing: 12) {
                    switch question.question.body {
                    case .choice(let choice): OptionsView(question: question, choice: choice)
                    case .typed(let task): WritingView(question: question, task: task, say: { app.services.speaker.say(task.spoken ?? "") }, cannotListen: cannotListen)
                    case .passage(let task): WordBankView(question: question, task: task)
                    }
                    feedback
                }
            }
            .padding()
        }
        .gentle(question.isAnswered)
        .toolbar {
            if let skip, !question.isAnswered {
                ToolbarItem(placement: .topBarTrailing) { Button("Skip this word", systemImage: "forward", action: skip).accessibilityIdentifier("skip") }
            }
        }
        .sensoryFeedback(trigger: question.isAnswered) { _, _ in question.state == .answered(isRight: true) ? .success : .warning }
        .onChange(of: question.isAnswered) { isOnVerdict = true }
        .onChange(of: phase) { if phase == .active { question.resume() } else { question.pause() } } // time in the background does not count
    }

    @ViewBuilder private var feedback: some View {
        if case .answered(let isRight) = question.state {
            VStack(alignment: .leading, spacing: 12) {
                Label(question.verdict, systemImage: isRight ? "checkmark.circle.fill" : "arrow.uturn.backward.circle.fill")
                    .font(.title3.weight(.semibold))
                    .symbolEffect(.bounce, options: .nonRepeating, value: question.isAnswered)
                    .foregroundStyle(Color.brand(isRight ? .right : .wrong))
                    .accessibilityFocused($isOnVerdict)
                    .accessibilityIdentifier("verdict")
                if case .typed(let task) = question.question.body { Text(task.note).foregroundStyle(Color.brand(.ink)) }
                Button("Continue", action: next).buttonStyle(MainButton()).keyboardShortcut(.defaultAction).accessibilityIdentifier("next")
                NavigationLink(value: WordRoute(id: question.question.word, app: app)) {
                    Label("See “\(app.lexicon.text(question.question.word))”", systemImage: "character.book.closed").frame(minHeight: 44)
                }
            }
            .padding(.top, 4)
        } else if case .choice = question.question.body {
            Button("I don't know") { question.giveUp() }.buttonStyle(QuietButton()).accessibilityIdentifier("dont-know")
        }
    }
}

extension Kind {
    /// What to do, above a question.
    var task: String {
        switch self {
        case .meaning: "What does it mean?"
        case .reverse: "Which word is it?"
        case .synonym: "Which word means the same?"
        case .opposite: "Which word means the opposite?"
        case .oddOneOut: "Which word does not belong?"
        case .wordParts: "What does this part mean?"
        case .recall: "Write the word"
        case .dictation: "Write what you hear"
        case .fillTheGap: "Which word fills the gap?"
        case .whichMeaning: "What does it mean here?"
        case .rightUse: "Where is the word used right?"
        case .passage: "Fill the gaps"
        case .claim, .madeUp: "Do you know this word?"
        }
    }
}

/// The part of a question that is read before the answers.
struct PromptView: View {
    let question: QuestionModel

    var body: some View {
        switch question.question.body {
        case .choice(let choice):
            switch choice.prompt {
            case .word(let word, let part): Headword(word: word, part: part.label)
            case .definition(let text, let part):
                VStack(alignment: .leading, spacing: 6) {
                    Text(Spoken.gaps(text)).font(.title3)
                    Text(part.label).font(.subheadline).foregroundStyle(Color.brand(.quiet))
                }
            case .sentence(let before, let word, let after, let credit):
                VStack(alignment: .leading, spacing: 10) {
                    sentence(before, word, after).font(.serif(.title3, .regular)).lineSpacing(4)
                        .accessibilityLabel(before + (word ?? (question.isAnswered ? choice.options[choice.answer].text : "blank")) + after)
                    Text(credit).font(.footnote).foregroundStyle(Color.brand(.quiet))
                }
            case .none: EmptyView()
            case .part(let part, let word, let language):
                VStack(alignment: .leading, spacing: 6) {
                    Text(part).font(.serif(.largeTitle))
                    Text("in “\(word)”, from \(language)").foregroundStyle(Color.brand(.quiet))
                }
            }
        case .typed(let task):
            VStack(alignment: .leading, spacing: 6) {
                Text(Spoken.gaps(task.definition)).font(.title3)
                Text(task.part.label).font(.subheadline).foregroundStyle(Color.brand(.quiet))
            }
        case .passage(let task): PassageView(question: question, task: task)
        }
    }

    /// The sentence with its gap, or with the word marked. After the answer the gap is filled.
    private func sentence(_ before: String, _ word: String?, _ after: String) -> Text {
        var middle: AttributedString
        if let word {
            middle = AttributedString(word)
            middle.swiftUI.font = .serif(.title3, .bold)
            middle.swiftUI.underlineStyle = .single
        } else if question.isAnswered, case .choice(let choice) = question.question.body {
            middle = AttributedString(" \(choice.options[choice.answer].text) ")
            middle.swiftUI.backgroundColor = .brand(.marigold)
            middle.swiftUI.foregroundColor = .brand(.onMarigold)
        } else {
            middle = AttributedString("\u{2003}\u{2003}\u{2003}\u{2003}")
            middle.swiftUI.underlineStyle = .single
            middle.swiftUI.backgroundColor = .brand(.line)
        }
        return Text(AttributedString(before) + middle + AttributedString(after))
    }
}

/// A word as the subject of a question.
struct Headword: View {
    let word: String
    let part: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(word).font(.serif(.largeTitle, .bold)).foregroundStyle(Color.brand(.ink)).minimumScaleFactor(0.5).accessibilityIdentifier("headword")
            Text(part).font(.subheadline).foregroundStyle(Color.brand(.quiet))
        }
        .accessibilityElement(children: .combine)
    }
}

/// Hidden words in a definition, for the eye and for the ear.
enum Spoken {
    /// Each hidden word is a bar as wide as the word "blank", which stands in it unseen. So VoiceOver reads what is on the screen, and the
    /// text needs as much room as its label.
    static func gaps(_ text: String) -> AttributedString {
        var bar = AttributedString("blank")
        bar.swiftUI.foregroundColor = .brand(.amber)
        bar.swiftUI.backgroundColor = .brand(.amber)
        let parts = text.components(separatedBy: "▢▢▢").map { AttributedString($0) }
        return parts.dropFirst().reduce(parts[0]) { $0 + bar + $1 }
    }

    static func aloud(_ text: String) -> String { text.replacingOccurrences(of: "▢▢▢", with: "blank") }
}

/// The options to choose from, and after the answer what each of them was.
struct OptionsView: View {
    let question: QuestionModel
    let choice: Question.Choice

    var body: some View {
        ForEach(choice.options.indices, id: \.self) { place in
            let option = choice.options[place]
            Button { question.choose(place) } label: {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        text(option).multilineTextAlignment(.leading)
                        if question.isAnswered, let note = option.note { Text(note).font(.footnote).foregroundStyle(Color.brand(.quiet)).multilineTextAlignment(.leading) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if let look = look(place) { Image(systemName: look.symbol).font(.title3).foregroundStyle(Color.brand(look.role)).accessibilityHidden(true) }
                }
                .padding(14)
                .frame(minHeight: 52)
                .foregroundStyle(Color.brand(.ink))
                .background(Color.brand(.card), in: .rect(cornerRadius: 16))
                .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Color.brand(look(place)?.role ?? .line), lineWidth: look(place) == nil ? 1.5 : 2.5) }
                .contentShape(.rect(cornerRadius: 16))
            }
            .buttonStyle(.plain)
            .shake(look(place)?.role == .wrong ? 1 : 0)
            .allowsHitTesting(!question.isAnswered)
            .accessibilityLabel(Spoken.aloud(option.text))
            .accessibilityValue(value(place, option))
            .accessibilityIdentifier(identifier(place))
        }
    }

    private func identifier(_ place: Int) -> String {
        #if UITESTS
        if place == choice.answer { return "option-\(place)-right" } // lets a UI test answer like someone who knows the word
        #endif
        return "option-\(place)"
    }

    private func text(_ option: Question.Option) -> Text {
        guard let marked = option.marked else { return Text(Spoken.gaps(option.text)) }
        var word = AttributedString(option.text.slice(marked))
        word.swiftUI.font = .body.bold()
        word.swiftUI.underlineStyle = .single
        return Text(AttributedString(option.text.slice(0..<marked.lowerBound)) + word + AttributedString(option.text.slice(marked.upperBound..<option.text.unicodeScalars.count)))
    }

    private func look(_ place: Int) -> (symbol: String, role: Palette.Role)? {
        guard question.isAnswered else { return nil }
        if place == choice.answer { return ("checkmark.circle.fill", .right) }
        return place == question.chosen ? ("xmark.circle.fill", .wrong) : nil
    }

    private func value(_ place: Int, _ option: Question.Option) -> String {
        guard question.isAnswered else { return "" }
        let mark = place == choice.answer ? "Right answer" : place == question.chosen ? "Your answer, wrong" : "Wrong"
        return [mark, option.note].compactMap { $0 }.joined(separator: ". ")
    }
}

/// Writing a word, from its meaning or from its sound.
struct WritingView: View {
    @Bindable var question: QuestionModel
    let task: Question.Typed
    let say: () -> Void
    var cannotListen: (() -> Void)?
    @FocusState private var isWriting: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if task.spoken != nil {
                Button("Hear it again", systemImage: "speaker.wave.2.fill", action: say).buttonStyle(QuietButton()).accessibilityIdentifier("say")
            } else {
                Text("Starts with “\(task.firstLetter)”, \(count(task.length, "letter"))").foregroundStyle(Color.brand(.quiet))
            }
            TextField("The word", text: $question.typed)
                .font(.serif(.title2, .medium))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($isWriting)
                .onSubmit { question.submit() }
                .disabled(question.isAnswered)
                .padding(14)
                .background(Color.brand(.card), in: .rect(cornerRadius: 16))
                .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Color.brand(isWriting ? .amber : .line), lineWidth: 2) }
                .accessibilityIdentifier("writing")
            if case .secondTry(let help) = question.state { Text(help).foregroundStyle(Color.brand(.amber)).accessibilityIdentifier("second-try") }
            if !question.isAnswered {
                Button("Check") { question.submit() }.buttonStyle(MainButton()).disabled(question.typed.isEmpty).accessibilityIdentifier("check")
                Button("I don't know") { question.giveUp() }.buttonStyle(QuietButton()).accessibilityIdentifier("dont-know")
                if task.spoken != nil, let cannotListen { Button("I can't listen now", action: cannotListen).frame(maxWidth: .infinity, minHeight: 44) }
            }
        }
        .onAppear {
            if task.spoken != nil { say() }
            isWriting = true
        }
        .onChange(of: question.isAnswered) { isWriting = false }
    }
}

/// A paragraph with gaps. A tap on a gap chooses it.
struct PassageView: View {
    let question: QuestionModel
    let task: Question.PassageTask

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(text)
                .font(.serif(.body, .regular))
                .lineSpacing(7)
                .environment(\.openURL, OpenURLAction { url in
                    if let gap = Int(url.lastPathComponent) { question.select(gap: gap) }
                    return .handled
                })
                .accessibilityIdentifier("passage")
            Text(task.credit).font(.footnote).foregroundStyle(Color.brand(.quiet))
        }
    }

    private var text: AttributedString {
        task.pieces.reduce(into: AttributedString()) { out, piece in
            switch piece {
            case .text(let words): out += AttributedString(words)
            case .gap(let gap): out += filled(gap)
            }
        }
    }

    private func filled(_ gap: Int) -> AttributedString {
        let word = question.placed[gap].map { task.bank[$0] }
        var out = AttributedString(" \(word ?? "\(gap + 1)\u{2003}\u{2003}") ")
        if question.isAnswered {
            let isRight = question.isRight(gap: gap)
            out.swiftUI.foregroundColor = .brand(isRight ? .right : .wrong)
            out.swiftUI.font = .serif(.body, .bold)
            if !isRight {
                if word != nil { out.swiftUI.strikethroughStyle = .single }
                var right = AttributedString("\(task.answers[gap]) ")
                right.swiftUI.foregroundColor = .brand(.right)
                right.swiftUI.font = .serif(.body, .bold)
                out += right
            }
        } else {
            out.link = URL(string: "gap:/\(gap)")
            out.swiftUI.foregroundColor = .brand(.onMarigold)
            out.swiftUI.backgroundColor = .brand(.marigold)
            out.swiftUI.underlineStyle = question.gap == gap ? .single : nil
            if question.gap != gap {
                out.swiftUI.foregroundColor = .brand(.ink)
                out.swiftUI.backgroundColor = .brand(.line)
            }
        }
        return out
    }
}

/// The words to put into the gaps.
struct WordBankView: View {
    let question: QuestionModel
    let task: Question.PassageTask

    var body: some View {
        if !question.isAnswered {
            Text(question.gap.map { "Gap \($0 + 1) of \(task.answers.count)" } ?? "Tap a gap to change it").foregroundStyle(Color.brand(.quiet)).accessibilityIdentifier("gap")
            Flow {
                ForEach(task.bank.indices, id: \.self) { place in
                    let isUsed = question.placed.contains(place)
                    Button { question.place(place) } label: { Chip(text: task.bank[place]).opacity(isUsed ? 0.45 : 1) }
                        .buttonStyle(.plain)
                        .accessibilityValue(isUsed ? "Used" : "")
                        .accessibilityIdentifier("bank-\(place)")
                }
            }
            Button("Check") { question.check() }.buttonStyle(MainButton()).disabled(!question.isPassageFull).accessibilityIdentifier("check")
            Button("Show me the rest") { question.giveUp() }.buttonStyle(QuietButton()).accessibilityIdentifier("dont-know")
        }
    }
}
