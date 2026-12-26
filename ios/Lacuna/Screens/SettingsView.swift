import LacunaKit
import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    static let lacunaBackup = UTType(exportedAs: "app.lacuna.backup")
}

/// Everything the user can set.
struct SettingsView: View {
    private enum Files { case backup, folder }
    private enum Erasing { case no, asked, askedAgain }

    @Environment(\.dismiss) private var dismiss
    @State private var model: SettingsModel
    @State private var key = ""
    @State private var choosing: Files?
    @State private var isChoosing = false
    @State private var backup: URL?
    @State private var isSaving = false
    /// How often the user has said that all progress may go.
    @State private var erasing = Erasing.no
    let app: AppModel

    init(app: AppModel) {
        self.app = app
        _model = State(initialValue: SettingsModel(app: app))
    }

    var body: some View {
        NavigationStack {
            Form {
                if let message = model.message { Section { Text(message).foregroundStyle(Color.brand(.ink)).accessibilityIdentifier("message") } }
                study
                words
                reminder
                official
                copies
                about
                erase
            }
            .scrollContentBackground(.hidden)
            .paper()
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.accessibilityIdentifier("done") } }
        }
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: choosing == .folder ? [.folder] : [.lacunaBackup, .data]) { result in
            guard case .success(let url) = result else { return }
            if choosing == .folder { model.chooseFolder(url) } else { open(url) }
        }
        .fileMover(isPresented: $isSaving, file: backup) { _ in backup = nil }
    }

    /// One setting as something a control can change.
    private func setting<Value>(_ path: WritableKeyPath<Settings, Value>) -> Binding<Value> {
        Binding { app.settings[keyPath: path] } set: { new in
            var settings = app.settings
            settings[keyPath: path] = new
            app.change(settings)
        }
    }

    private var study: some View {
        Section("Study") {
            Picker("Minutes a day", selection: setting(\.minutes)) { ForEach(Set(Settings.minuteChoices + [app.settings.minutes]).sorted(), id: \.self) { Text("\($0)") } }
            Picker("Mastered means", selection: setting(\.bar)) { ForEach(Bar.allCases, id: \.self) { Text($0.title) } }
            Text(app.settings.bar.explanation).font(.footnote).foregroundStyle(Color.brand(.quiet))
            Picker("Remember", selection: setting(\.retention)) { ForEach(Settings.retentionChoices, id: \.self) { Text(percent($0)) } }
            Text("How sure Lacuna is that you still know a word when it comes back. More means more reviews.").font(.footnote).foregroundStyle(Color.brand(.quiet))
        }
        .listRowBackground(Color.brand(.card))
    }

    private var words: some View {
        Section("Words") {
            ForEach(Tier.allCases, id: \.self) { tier in
                Toggle(isOn: Binding { app.settings.tiers.contains(tier) } set: { isOn in
                    var settings = app.settings
                    if isOn { settings.tiers.insert(tier) } else if settings.tiers.count > 1 { settings.tiers.remove(tier) }
                    app.change(settings)
                }) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(tier.title): \(count(app.lexicon.counts[tier]?.families ?? 0, "family"))")
                        Text(tier.explanation).font(.footnote).foregroundStyle(Color.brand(.quiet))
                    }
                }
                .accessibilityIdentifier("tier-\(tier.title)")
            }
            Toggle(isOn: setting(\.checksEveryWord)) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Check every word")
                    Text("Nothing is assumed: every word is asked, also those you surely know. Your list gets much longer.").font(.footnote).foregroundStyle(Color.brand(.quiet))
                }
            }
            .accessibilityIdentifier("check-every-word")
            Toggle("Study derived words one by one", isOn: setting(\.includesDerived))
            Toggle("Ask offensive words too", isOn: setting(\.includesOffensive))
        }
        .listRowBackground(Color.brand(.card))
    }

    private var reminder: some View {
        Section("Reminder") {
            Toggle("Every day", isOn: Binding { app.settings.reminder != nil } set: { isOn in Task { await model.setReminder(isOn ? 20 * 60 : nil) } }).accessibilityIdentifier("reminder")
            if let minute = app.settings.reminder {
                DatePicker("At", selection: Binding { Calendar.current.startOfDay(for: app.now).addingTimeInterval(Double(minute) * 60) } set: { date in
                    let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                    Task { await model.setReminder((parts.hour ?? 0) * 60 + (parts.minute ?? 0)) }
                }, displayedComponents: .hourAndMinute)
            }
        }
        .listRowBackground(Color.brand(.card))
    }

    private var official: some View {
        Section {
            if model.hasKey {
                LabeledContent("Your key", value: "Saved")
                LabeledContent("Lookups today", value: "\(number(model.lookups)) of \(number(MerriamWebster.dailyLimit))")
                Button("Remove the key", role: .destructive) { model.save(key: "") }.accessibilityIdentifier("remove-key")
            } else {
                SecureField("Collegiate Dictionary key", text: $key).textInputAutocapitalization(.never).autocorrectionDisabled().accessibilityIdentifier("key")
                Button("Save the key") {
                    model.save(key: key)
                    if model.hasKey { key = "" }
                }
                .disabled(key.isEmpty)
                .accessibilityIdentifier("save-key")
                Link("Get a free key at dictionaryapi.com", destination: MerriamWebster.site)
            }
        } header: {
            Text("Merriam-Webster")
        } footer: {
            Text("With a key of your own, the official entry appears on the page of a word when you ask for it. The key stays in the Keychain of this device. Lacuna is independent of Merriam-Webster and is not endorsed by them.")
        }
        .listRowBackground(Color.brand(.card))
    }

    private var copies: some View {
        Section {
            Button("Make a backup") {
                backup = model.makeBackup()
                #if UITESTS
                Rehearsal.backup = backup
                #else
                isSaving = backup != nil
                #endif
            }
            .accessibilityIdentifier("backup")
            Button("Restore a backup") {
                #if UITESTS
                if let made = Rehearsal.backup { model.check(made) }
                #else
                choosing = .backup
                isChoosing = true
                #endif
            }
            .accessibilityIdentifier("restore")
            // asked here and not in a dialog: on iPhone a dialog that is due while the list of files closes may never open
            if let candidate = model.candidate {
                let summary = candidate.summary, last = summary.last.map { ", the last one of \($0.formatted(.dateTime.day().month().year()))" } ?? ""
                Text("The backup has \(count(summary.answers, "answer")) and \(count(summary.words, "taught word"))\(last). What is on this device now will be gone.")
                    .foregroundStyle(Color.brand(.ink))
                Button("Replace my progress", role: .destructive) { Task { await model.restore(candidate) } }.accessibilityIdentifier("replace")
                Button("Keep my progress") { model.forgetCandidate() }
            }
            if let folder = model.folder {
                LabeledContent("Copies go to", value: folder)
                Button("Stop copying") { model.chooseFolder(nil) }
            } else {
                Button("Copy to a folder after every session") {
                    choosing = .folder
                    isChoosing = true
                }
            }
        } header: {
            Text("Backup")
        } footer: {
            Text("Choose a folder in iCloud Drive to have your progress on another device too. A backup does not contain your key.")
        }
        .listRowBackground(Color.brand(.card))
    }

    private var about: some View {
        Section("About") {
            NavigationLink("Sources and licences") { SourcesView(app: app) }.accessibilityIdentifier("sources")
            LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
            LabeledContent("Words", value: app.lexicon.version)
        }
        .listRowBackground(Color.brand(.card))
    }

    /// Asks twice, both times in the page. A dialog does not work here: when it opens on iPhone, the list jumps to its top, the button that
    /// the dialog belongs to is gone, and so is the dialog (seen in recordings of 25 December 2026).
    private var erase: some View {
        Section {
            if erasing == .no {
                Button("Erase all progress", role: .destructive) { erasing = .asked }.accessibilityIdentifier("erase")
            } else {
                Text("This erases every answer, result and setting on this device, and cannot be undone. Make a backup first if you may want them again.").foregroundStyle(Color.brand(.ink))
                // the second time the two buttons change places, so that a double tap erases nothing
                if erasing == .asked { Button("Erase everything", role: .destructive) { erasing = .askedAgain }.accessibilityIdentifier("erase-everything") }
                Button("Keep my progress") { erasing = .no }
                if erasing == .askedAgain {
                    Button("Yes, erase for good", role: .destructive) {
                        erasing = .no
                        Task { await model.erase() }
                    }
                    .accessibilityIdentifier("erase-for-good")
                }
            }
        }
        .listRowBackground(Color.brand(.card))
    }

    /// Reads a file that the user picked in Files. It is copied first, because iOS closes it again.
    private func open(_ url: URL) {
        let isOpen = url.startAccessingSecurityScopedResource()
        defer { if isOpen { url.stopAccessingSecurityScopedResource() } }
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent("chosen.lacuna")
        try? FileManager.default.removeItem(at: copy)
        do {
            try FileManager.default.copyItem(at: url, to: copy)
            model.check(copy)
        } catch {
            model.check(url)
        }
    }
}

/// Who made the words, and on what terms.
struct SourcesView: View {
    let app: AppModel

    var body: some View {
        List {
            Section {
                Text("Lacuna has no text from Merriam-Webster. Its words, meanings and sentences come from these open sources. Every source was changed: selected, joined and shortened.")
            }
            .listRowBackground(Color.brand(.card))
            ForEach(app.lexicon.sources()) { source in
                VStack(alignment: .leading, spacing: 4) {
                    Text(source.name).font(.headline)
                    Text(source.gives)
                    Text(source.credit).font(.footnote).foregroundStyle(Color.brand(.quiet))
                    Text("Licence: \(source.licence)").font(.footnote).foregroundStyle(Color.brand(.quiet))
                    if let url = URL(string: source.home) { Link("Website", destination: url).font(.footnote).frame(minHeight: 44).accessibilityLabel("Website of \(source.name)") }
                }
                .listRowBackground(Color.brand(.card))
            }
        }
        .foregroundStyle(Color.brand(.ink))
        .scrollContentBackground(.hidden)
        .paper()
        .navigationTitle("Sources and licences")
        .navigationBarTitleDisplayMode(.inline)
    }
}
