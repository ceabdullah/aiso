import SwiftUI

@main
struct AISOApp: App {
    @State private var session = Session()

    var body: some Scene {
        WindowGroup {
            Group {
                if session.isPaired {
                    RootView()
                } else {
                    PairView()
                }
            }
            .environment(session)
            .tint(.aisoAccent)
            // Pairing links from the Security tab open the app directly.
            .onOpenURL { url in
                Task { await session.pair(link: url.absoluteString) }
            }
            #if DEBUG
            // Simulator testing: `SIMCTL_CHILD_AISO_PAIR_LINK=aiso://pair?... xcrun simctl launch booted com.aiso.mobile`.
            .task {
                if !session.isPaired, let link = ProcessInfo.processInfo.environment["AISO_PAIR_LINK"] {
                    await session.pair(link: link)
                }
            }
            #endif
        }
    }
}

struct RootView: View {
    @Environment(Session.self) private var session
    #if DEBUG
    // Simulator screenshots: SIMCTL_CHILD_AISO_TAB=answers opens on that tab.
    @State private var tab = ProcessInfo.processInfo.environment["AISO_TAB"] ?? "summary"
    #else
    @State private var tab = "summary"
    #endif

    var body: some View {
        TabView(selection: $tab) {
            SummaryView().tabItem { Label("Summary", systemImage: "gauge.with.dots.needle.50percent") }.tag("summary")
            AnswersView().tabItem { Label("Answers", systemImage: "text.bubble") }.tag("answers")
            SuggestionsView().tabItem { Label("Suggestions", systemImage: "lightbulb") }.tag("suggestions")
            ContentBoardView().tabItem { Label("Content", systemImage: "square.and.pencil") }.tag("content")
            MoreView().tabItem { Label("More", systemImage: "ellipsis.circle") }.tag("more")
        }
        .task { await session.refreshMe() }
    }
}
