import LacunaKit
import SwiftUI

/// The frame of everything that is taken from start to end: a way out, how far it is, and the content.
struct Stage<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    @State private var isLeaving = false
    let title: String
    let progress: Double?
    /// Asked before leaving, or nil when nothing is open.
    let question: String?
    var onLeave: () -> Void = {}
    @ViewBuilder let content: Content

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let progress { GapBar(value: progress, label: "Done").padding(.horizontal).padding(.bottom, 8) }
                content.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .paper()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close", systemImage: "xmark") { if question == nil { leave() } else { isLeaving = true } }.accessibilityIdentifier("close")
                }
            }
            .confirmationDialog(question ?? "", isPresented: $isLeaving, titleVisibility: .visible) {
                Button("Leave", role: .destructive, action: leave)
                Button("Stay", role: .cancel) {}
            } message: {
                Text("The answers you gave are kept.")
            }
            .wordPages()
        }
    }

    private func leave() {
        onLeave()
        dismiss()
    }
}

/// A study session.
struct SessionView: View {
    @State private var session: SessionModel?
    let app: AppModel

    init(app: AppModel) { self.app = app }

    var body: some View {
        Group {
            if let session { SessionStage(session: session, app: app) } else { Color.clear.paper() }
        }
        // Not in the init: that runs again whenever the screen underneath changes, and after the last answer another SessionModel
        // would end the session while the first one still shows the question.
        .onAppear { if session == nil { session = SessionModel(app: app) } }
    }
}

private struct SessionStage: View {
    @Environment(\.dismiss) private var dismiss
    let session: SessionModel
    let app: AppModel

    var body: some View {
        // leaving keeps the session, so there is nothing to ask
        Stage(title: session.isOver ? "Done for now" : session.reason, progress: session.isOver ? nil : session.progress, question: nil) {
            switch session.screen {
            case .question(let question):
                QuestionView(question: question, app: app, skip: { session.skipWord() }, cannotListen: { session.cannotListen() }, next: { session.next() }).id(ObjectIdentifier(question))
            case .lesson(let page):
                LessonView(page: page, app: app) { session.next() }.id(page.id)
            case .summary(let summary):
                SummaryView(summary: summary, app: app) { dismiss() }
            }
        }
        .environment(app)
    }
}

extension SessionModel {
    var isOver: Bool { if case .summary = screen { true } else { false } }
}

/// The lesson of a new word: its page, and a button to go on.
struct LessonView: View {
    let page: WordPage
    let app: AppModel
    let next: () -> Void

    var body: some View {
        ScrollView {
            WordPageView(page: page, app: app, isLesson: true).padding()
        }
        .safeAreaInset(edge: .bottom) {
            Button("Got it", action: next).buttonStyle(MainButton()).readable(480).padding().accessibilityIdentifier("next")
        }
    }
}

/// What a session brought.
struct SummaryView: View {
    let summary: SessionModel.Summary
    let app: AppModel
    let done: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 16) {
                    Mark().frame(width: 72)
                    Text(headline).font(.serif(.title)).foregroundStyle(Color.brand(.ink)).accessibilityIdentifier("summary")
                }
                VStack(alignment: .leading, spacing: 8) {
                    if summary.right + summary.wrong > 0 {
                        Text("\(number(summary.right)) of \(count(summary.right + summary.wrong, "answer")) right, in \(count(summary.minutes, "minute")).")
                    }
                    if summary.waiting > 0 { Text("\(count(summary.waiting, "review")) wait for another session.") }
                }
                .foregroundStyle(Color.brand(.ink))
                WordChips(title: "You learned", words: summary.taught, app: app)
                WordChips(title: "You knew already", words: summary.found, app: app)
                Button("Done", action: done).buttonStyle(MainButton()).accessibilityIdentifier("done")
            }
            .padding()
            .readable()
        }
    }

    private var headline: String {
        switch (summary.taught.count, summary.found.count) {
        case (0, 0): "Done."
        case (let taught, 0): "\(count(taught, "gap")) filled."
        case (0, let found): "\(count(found, "word")) off your list."
        case (let taught, let found): "\(count(taught, "gap")) filled, \(count(found, "word")) off your list."
        }
    }
}

/// Words to look at, each leading to its page.
struct WordChips: View {
    let title: String
    let words: [WordID]
    let app: AppModel

    var body: some View {
        if !words.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Heading(title)
                Flow {
                    ForEach(words, id: \.self) { id in
                        NavigationLink(value: WordRoute(id: id, app: app)) { Chip(text: app.lexicon.text(id)) }.buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

struct Chip: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.serif(.body, .medium))
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .foregroundStyle(Color.brand(.ink))
            .background(Color.brand(.card), in: .rect(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Color.brand(.line), lineWidth: 1.5) }
    }
}
