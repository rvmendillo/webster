import LacunaKit
import SwiftUI

/// The third tab: search, and every word with where it stands.
struct WordsView: View {
    @State private var model: WordsModel
    let app: AppModel

    init(app: AppModel) {
        self.app = app
        _model = State(initialValue: WordsModel(app: app))
    }

    /// Everything that makes the list another one.
    private struct Wish: Equatable {
        let query: String, filter: WordsModel.Filter, tier: Tier?, order: WordsModel.Order, letter: String?, edition: Int
    }

    var body: some View {
        List {
            Section {
                ForEach(model.rows) { row in
                    NavigationLink(value: WordRoute(id: row.id, app: app)) { WordRow(row: row) }
                        .onAppear { model.showMore(after: row) }
                        .accessibilityIdentifier("row-\(row.text)")
                }
                .listRowBackground(Color.brand(.card))
            } header: {
                Text(count(model.count, model.isSearch ? "match" : "word").replacing("matchs", with: "matches")).foregroundStyle(Color.brand(.quiet))
            }
        }
        .scrollContentBackground(.hidden)
        .paper()
        .overlay {
            if model.rows.isEmpty {
                if model.isSearch { ContentUnavailableView.search(text: model.query) } else { ContentUnavailableView("No words here", systemImage: "tray", description: Text("Choose another list.")) }
            }
        }
        .navigationTitle(model.filter == .all ? "Words" : model.filter.title)
        .searchable(text: $model.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Any word, in any form") // in sight on iPad too
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("Choose words", systemImage: "line.3.horizontal.decrease.circle") {
                    Picker("List", selection: $model.filter) { ForEach(WordsModel.Filter.allCases) { Text($0.title).tag($0) } }
                    Picker("Order", selection: $model.order) { ForEach(WordsModel.Order.allCases) { Text($0.title).tag($0) } }
                    Picker("Set", selection: $model.tier) {
                        Text("My sets").tag(Tier?.none)
                        ForEach(Tier.allCases, id: \.self) { Text($0.title).tag(Tier?.some($0)) }
                    }
                    .pickerStyle(.menu)
                    Picker("First letter", selection: $model.letter) {
                        Text("Any").tag(String?.none)
                        ForEach("ABCDEFGHIJKLMNOPQRSTUVWXYZ".map(String.init), id: \.self) { Text($0).tag(String?.some($0)) }
                    }
                    .pickerStyle(.menu)
                }
                .accessibilityIdentifier("filter")
            }
        }
        .task(id: Wish(query: model.query, filter: model.filter, tier: model.tier, order: model.order, letter: model.letter, edition: app.learner.edition)) { await model.update() }
        .wordPages()
    }
}

struct WordRow: View {
    @Environment(\.dynamicTypeSize) private var textSize
    let row: WordsModel.Row

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if textSize.isAccessibilitySize {
                word
                status
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline) {
                        word
                        Spacer(minLength: 8)
                        status
                    }
                    VStack(alignment: .leading) {
                        word
                        status
                    }
                }
            }
            Text(row.definition).font(.subheadline).foregroundStyle(Color.brand(.quiet)).lineLimit(textSize.isAccessibilitySize ? 4 : 2)
            if let head = row.head { Text("Family of “\(head)”").font(.footnote).foregroundStyle(Color.brand(.quiet)) }
        }
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        .accessibilityElement(children: .combine)
    }

    private var word: some View { Text(row.text).font(.serif(.title3)).foregroundStyle(Color.brand(.ink)) }
    private var status: some View { StatusLabel(status: row.status).font(.footnote) }
}

extension Tier {
    var title: String {
        switch self {
        case .core: "Core"
        case .more: "More"
        case .old: "Old"
        }
    }

    var explanation: String {
        switch self {
        case .core: "The words of today's dictionaries."
        case .more: "Words of other dictionaries that people use."
        case .old: "Words that only Webster's dictionary of 1913 has."
        }
    }
}
