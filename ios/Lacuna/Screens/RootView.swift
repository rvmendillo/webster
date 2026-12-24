import LacunaKit
import SwiftUI

/// What is on the screen from the start: the logo while the words open, then the app.
struct RootView: View {
    let opening: Opening
    @State private var isWide = false

    var body: some View {
        Group {
            switch opening.state {
            case .opening:
                Lockup().frame(maxWidth: .infinity, maxHeight: .infinity).paper()
            case .failed(let message):
                TroubleView(opening: opening, message: message)
            case .ready(let app):
                Group {
                    if app.settings.hasFinishedOnboarding { MainView() } else { OnboardingView(app: app) }
                }
                .environment(app)
            }
        }
        .onGeometryChange(for: Bool.self) { $0.size.width > max($0.size.height, 640) } action: { isWide = $0 }
        .environment(\.isWide, isWide)
        .task {
            #if UITESTS
            let start = ContinuousClock.now
            await opening.open()
            print("OPENED in \(ContinuousClock.now - start)")
            #else
            await opening.open()
            #endif
        }
    }
}

/// The progress file cannot be opened. Nothing is lost without a word.
struct TroubleView: View {
    let opening: Opening
    let message: String
    @State private var isChoosing = false
    @State private var isSure = false

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Lockup()
                Text(message).multilineTextAlignment(.center)
                Button("Restore a backup") { isChoosing = true }.buttonStyle(MainButton())
                Button("Try again") { Task { await opening.open() } }.buttonStyle(QuietButton())
                Button("Start again") { isSure = true }.buttonStyle(QuietButton())
            }
            .padding(24)
            .readable(480)
        }
        .paper()
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.lacunaBackup, .data]) { result in
            guard case .success(let url) = result else { return }
            Task {
                let isOpen = url.startAccessingSecurityScopedResource()
                await opening.restore(url)
                if isOpen { url.stopAccessingSecurityScopedResource() }
            }
        }
        .confirmationDialog("Start again with no progress?", isPresented: $isSure, titleVisibility: .visible) {
            Button("Start again", role: .destructive) { Task { await opening.startAgain() } }
        } message: {
            Text("The damaged file stays on the device, but Lacuna will not use it.")
        }
    }
}

/// The four tabs. On iPad they can be a sidebar.
struct MainView: View {
    enum Place: Hashable { case today, tests, words, progress }

    @Environment(AppModel.self) private var app
    @State private var place = Place.today

    var body: some View {
        TabView(selection: $place) {
            Tab("Today", systemImage: "sun.max", value: .today) { NavigationStack { TodayView() } }
            Tab("Tests", systemImage: "checklist", value: .tests) { NavigationStack { TestsView() } }
            Tab("Words", systemImage: "character.book.closed", value: .words) { NavigationStack { WordsView(app: app) } }
            Tab("Progress", systemImage: "chart.line.uptrend.xyaxis", value: .progress) { NavigationStack { ProgressScreen(app: app) } }
        }
        .tabViewStyle(.sidebarAdaptable)
        .safeAreaInset(edge: .top) { Notice() }
    }
}

/// Something the user must know, such as a full disk.
struct Notice: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        if let notice = app.notice {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill").accessibilityHidden(true)
                Text(notice).font(.callout).frame(maxWidth: .infinity, alignment: .leading)
                Button("Close", systemImage: "xmark") { app.notice = nil }.labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44)
            }
            .foregroundStyle(Color.brand(.onMarigold))
            .padding(.leading, 16)
            .padding(.vertical, 8)
            .background(Color.brand(.marigold))
        }
    }
}
