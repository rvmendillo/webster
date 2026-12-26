import LacunaKit
import SwiftUI

/// The page of a word in the dictionary, and what can be done with it.
struct WordView: View {
    @State private var model: WordModel
    @State private var isStudying = false
    let app: AppModel

    init(id: WordID, app: AppModel) {
        self.app = app
        _model = State(initialValue: WordModel(id, app: app))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                WordPageView(page: model.page, app: app)
                SideBySide { standing } second: { OfficialView(model: model, app: app) }
            }
            .padding()
        }
        .paper()
        .navigationTitle(model.page.word.text)
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $isStudying) { SessionView(app: app) }
    }

    private var standing: some View {
        VStack(alignment: .leading, spacing: 14) {
            Heading("Where it stands")
            if model.studied != model.page.id {
                NavigationLink(value: WordRoute(id: model.studied, app: app)) { Text("It belongs to the family of “\(app.lexicon.text(model.studied))”.").multilineTextAlignment(.leading).frame(minHeight: 44) }
            }
            StatusLabel(status: model.status).font(.title3.weight(.semibold)).accessibilityIdentifier("status")
            Text(model.explanation).foregroundStyle(Color.brand(.ink))
            if let excuse = model.excuse { Text(excuse).font(.subheadline).foregroundStyle(Color.brand(.quiet)) }
            if model.isSkipped {
                Button("Put it back on my list") { model.skip(false) }.buttonStyle(QuietButton())
            } else {
                Button("Study it now") {
                    model.study()
                    isStudying = true
                }
                .buttonStyle(MainButton())
                .accessibilityIdentifier("study")
                if [.new, .checking, .assumed].contains(model.status) {
                    Button("I know it") { model.claim(true) }.buttonStyle(QuietButton()).accessibilityIdentifier("claim")
                    Button("I don't know it") { model.claim(false) }.buttonStyle(QuietButton())
                }
                Button("Leave it out") { model.skip(true) }.frame(maxWidth: .infinity, minHeight: 44).accessibilityIdentifier("skip")
            }
        }
        .card()
    }
}

/// Where a word stands, as a symbol and a word.
struct StatusLabel: View {
    let status: Status

    /// Not a Label: a list puts a wide space between its icon and its text.
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Image(systemName: symbol).accessibilityHidden(true)
            Text(status.title)
        }
        .foregroundStyle(Color.brand(role))
    }

    private var symbol: String {
        switch status {
        case .new: "circle.dashed"
        case .checking: "questionmark.circle"
        case .assumed, .claimed: "checkmark.circle"
        case .known: "checkmark.circle.fill"
        case .learning: "book"
        case .mastered: "star.fill"
        case .skipped: "forward.circle"
        }
    }

    private var role: Palette.Role {
        switch status {
        case .new, .skipped: .quiet
        case .checking, .learning: .amber
        case .assumed, .claimed, .known, .mastered: .right
        }
    }
}

/// The entry of Merriam-Webster's Collegiate Dictionary, asked for by a tap and shown with their logo. Nothing of it is stored.
struct OfficialView: View {
    @Environment(\.openURL) private var openURL
    let model: WordModel
    let app: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Heading("Merriam-Webster")
            switch model.official {
            case nil: ask
            case .entries(let entries, let logo): official(entries, logo)
            case .suggestions(let words): suggestions(words)
            case .some(let reply):
                Text(reply.message ?? "").accessibilityIdentifier("mw-message")
                ask
            }
            Text("Lacuna is independent of Merriam-Webster and is not endorsed by them.").font(.footnote).foregroundStyle(Color.brand(.quiet))
        }
        .foregroundStyle(Color.brand(.ink))
        .card()
    }

    @ViewBuilder private var ask: some View {
        if app.services.keys.read() == nil {
            Button("Open it on merriam-webster.com", systemImage: "safari") { openURL(model.website) }.buttonStyle(QuietButton()).accessibilityIdentifier("mw-website")
            Text("With your own free key, which you can add in Settings, the official entry appears here.").font(.subheadline).foregroundStyle(Color.brand(.quiet))
        } else {
            Button { Task { await model.lookUp() } } label: {
                if model.isLookingUp { ProgressView() } else { Text("Look up in Merriam-Webster") }
            }
            .buttonStyle(QuietButton())
            .disabled(model.isLookingUp)
            .accessibilityIdentifier("mw-look-up")
        }
    }

    @ViewBuilder private func suggestions(_ words: [String]) -> some View {
        Text(MerriamWebster.Reply.suggestions(words).message ?? "").accessibilityIdentifier("mw-message")
        Flow {
            ForEach(words, id: \.self) { word in
                if let id = app.lexicon.number(of: word) { NavigationLink(value: WordRoute(id: id, app: app)) { Chip(text: word) }.buttonStyle(.plain) } else { Text(word) }
            }
        }
    }

    @ViewBuilder private func official(_ entries: [OfficialEntry], _ logo: Data) -> some View {
        HStack(spacing: 12) {
            if let image = UIImage(data: logo) {
                Image(uiImage: image).resizable().scaledToFit().frame(width: 60, height: 60).background(.white, in: .circle).accessibilityLabel("Merriam-Webster logo")
            }
            Text("Merriam-Webster's Collegiate® Dictionary").font(.headline)
        }
        ForEach(entries) { entry in EntryView(entry: entry) }
        Link("See it on merriam-webster.com", destination: model.website).frame(minHeight: 44)
        Text("Content © Merriam-Webster, Incorporated. It is gone when Lacuna closes.").font(.footnote).foregroundStyle(Color.brand(.quiet))
    }
}

/// One entry of theirs, as they mark it up.
struct EntryView: View {
    let entry: OfficialEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(Text(entry.headword).font(.serif(.title2, .bold))) \(Text(entry.function).italic())").accessibilityAddTraits(.isHeader).accessibilityIdentifier("mw-entry")
            if !entry.pronunciations.isEmpty { Text("\\" + entry.pronunciations.joined(separator: ", ") + "\\").foregroundStyle(Color.brand(.quiet)).accessibilityHidden(true) }
            if entry.isOffensive { Text("Offensive").font(.footnote).foregroundStyle(Color.brand(.wrong)) }
            ForEach(entry.senses.indices, id: \.self) { place in
                let sense = entry.senses[place]
                VStack(alignment: .leading, spacing: 3) {
                    if let group = sense.group { Text(group).italic().foregroundStyle(Color.brand(.quiet)) }
                    Text(line(sense))
                    ForEach(sense.examples.indices, id: \.self) { Text(styled(sense.examples[$0])).font(.subheadline).foregroundStyle(Color.brand(.quiet)).padding(.leading, 14) }
                }
                .accessibilityElement(children: .combine)
            }
            if !entry.runOns.isEmpty { Text(entry.runOns.map { "\($0.word) \($0.function)" }.joined(separator: ", ")) }
            if !entry.origin.isEmpty { Text(AttributedString("Origin: ") + styled(entry.origin)).font(.subheadline) }
            if let first = entry.firstUse { Text("First known use: \(first)").font(.subheadline) }
        }
        .padding(.vertical, 6)
    }

    private func line(_ sense: OfficialEntry.Sense) -> AttributedString {
        var lead = AttributedString(sense.number.isEmpty ? "" : sense.number + " ")
        lead.swiftUI.font = .body.bold()
        var labels = AttributedString(sense.labels.isEmpty ? "" : sense.labels.joined(separator: ", ") + " ")
        labels.swiftUI.font = .body.italic()
        return lead + labels + styled(sense.text)
    }

    private func styled(_ runs: [TextRun]) -> AttributedString {
        runs.reduce(into: AttributedString()) { out, run in
            var text = AttributedString(run.text)
            switch run.style {
            case .plain: break
            case .italic: text.swiftUI.font = .body.italic()
            case .bold: text.swiftUI.font = .body.bold()
            case .smallCapitals, .crossReference: text.swiftUI.font = .body.smallCaps()
            case .raised:
                text.swiftUI.font = .caption2
                text.swiftUI.baselineOffset = 6
            case .lowered:
                text.swiftUI.font = .caption2
                text.swiftUI.baselineOffset = -3
            }
            out += text
        }
    }
}
