import LacunaKit
import SwiftUI

/// Leads to the page of a word, from anywhere.
struct WordRoute: Hashable {
    let id: WordID
    let app: AppModel
    static func == (a: WordRoute, b: WordRoute) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

extension View {
    func wordPages() -> some View { navigationDestination(for: WordRoute.self) { WordView(id: $0.id, app: $0.app) } }
}

/// Everything about a word. In a lesson the tested meaning stands out and the rest is shorter.
struct WordPageView: View {
    let page: WordPage
    let app: AppModel
    var isLesson = false

    var body: some View {
        SideBySide {
            VStack(alignment: .leading, spacing: 20) {
                title
                if isLesson { mainMeaning } else { meanings }
                sentences
            }
        } second: {
            VStack(alignment: .leading, spacing: 20) {
                WordChips(title: "Same meaning", words: page.synonyms, app: app)
                WordChips(title: "Opposite", words: page.opposites, app: app)
                parts
                WordChips(title: "Its family", words: page.family, app: app)
                if !isLesson { more }
            }
        }
    }

    private var title: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(page.word.text).font(.serif(.largeTitle, .bold)).foregroundStyle(Color.brand(.ink)).minimumScaleFactor(0.5).accessibilityAddTraits(.isHeader).accessibilityIdentifier("headword")
                if let sound = page.word.pronunciation { Text(sound).foregroundStyle(Color.brand(.quiet)).accessibilityHidden(true) }
                if let level = app.lexicon.cefr(page.id) { Text("Level \(level.label)").font(.footnote).foregroundStyle(Color.brand(.quiet)) }
            }
            Spacer(minLength: 0)
            Button("Hear it", systemImage: "speaker.wave.2.fill") { app.services.speaker.say(page.word.text) }
                .labelStyle(.iconOnly)
                .font(.title2)
                .frame(minWidth: 52, minHeight: 52)
                .background(Color.brand(.card), in: .circle)
                .accessibilityIdentifier("say")
        }
    }

    @ViewBuilder private var mainMeaning: some View {
        if let sense = page.tested {
            VStack(alignment: .leading, spacing: 6) {
                Text(sense.part.label).font(.subheadline).foregroundStyle(Color.brand(.quiet))
                Text(sense.definition).font(.title3).foregroundStyle(Color.brand(.ink))
                SenseLabels(sense: sense)
            }
            .card()
            .overlay(alignment: .leading) { Capsule().fill(Color.brand(.marigold)).frame(width: 5).padding(.vertical, 18) }
        }
    }

    private var meanings: some View {
        ForEach(page.groups) { group in
            VStack(alignment: .leading, spacing: 10) {
                Heading(group.part.label.capitalized)
                ForEach(Array(group.senses.enumerated()), id: \.element.id) { place, sense in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(place + 1)").font(.serif(.body)).foregroundStyle(Color.brand(.amber)).monospacedDigit()
                        VStack(alignment: .leading, spacing: 2) {
                            Text(sense.definition).foregroundStyle(Color.brand(.ink))
                            SenseLabels(sense: sense)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .card()
        }
    }

    @ViewBuilder private var sentences: some View {
        let shown = page.examples.prefix(isLesson ? 2 : 5)
        if !shown.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Heading("In a sentence")
                ForEach(shown) { example in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(marked(example)).font(.serif(.body, .regular)).foregroundStyle(Color.brand(.ink))
                        Text(example.credit ?? example.origin.label).font(.footnote).foregroundStyle(Color.brand(.quiet))
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .card()
        }
    }

    private func marked(_ example: Example) -> AttributedString {
        var word = AttributedString(example.spelled)
        word.swiftUI.font = .serif(.body, .bold)
        word.swiftUI.foregroundColor = .brand(.amber)
        return AttributedString(example.before) + word + AttributedString(example.after)
    }

    @ViewBuilder private var parts: some View {
        if !page.parts.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Heading("Built from")
                ForEach(page.parts) { part in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(Text(part.part.spelling).font(.serif(.body, .bold))) \(part.part.meaning)").foregroundStyle(Color.brand(.ink))
                        Text(part.part.language).font(.footnote).foregroundStyle(Color.brand(.quiet))
                        if !part.words.isEmpty {
                            Text("Also in " + part.words.prefix(5).map(app.lexicon.text).joined(separator: ", ")).font(.subheadline).foregroundStyle(Color.brand(.quiet))
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .card()
        }
    }

    @ViewBuilder private var more: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !page.forms.isEmpty {
                Heading("Forms")
                Text(page.forms.map { "\($0.text) (\($0.kind.label))" }.joined(separator: ", "))
            }
            if let origin = page.word.origin {
                Heading("Origin")
                Text(origin)
            }
            if let old = page.oldEntry {
                Heading("In 1913")
                Text(old)
                Text("From Webster's Dictionary of 1913. Its wording and its views are those of its time.").font(.footnote).foregroundStyle(Color.brand(.quiet))
            }
            Heading("Found in")
            Text(page.word.sources.names.joined(separator: ", "))
        }
        .foregroundStyle(Color.brand(.ink))
        .card()
    }
}

struct SenseLabels: View {
    let sense: Sense
    var body: some View {
        if !sense.labels.isEmpty { Text(sense.labels.joined(separator: ", ")).font(.footnote).foregroundStyle(Color.brand(.quiet)) }
    }
}
