import SwiftData
import SwiftUI

/// The five top-level sections. The web app's Labels page lives under Tools, next to storage locations.
enum AppTab: String, Hashable {
    case home, stash, projects, patterns, tools
}

/// The signed-in app: a tab bar with one navigation stack per tab.
///
/// On iOS 26 the system tab bar is Liquid Glass automatically; it floats over content and
/// shrinks while scrolling down.
struct MainTabView: View {
    let user: User

    /// `@SceneStorage` remembers the selected tab if iOS relaunches the app in the background.
    @SceneStorage("selectedTab") private var selection = AppTab.home

    var body: some View {
        TabView(selection: $selection) {
            Tab("Home", systemImage: "house", value: AppTab.home) {
                HomeView(user: user)
            }
            Tab("Stash", systemImage: "basket", value: AppTab.stash) {
                StashView()
            }
            Tab("Projects", systemImage: "list.bullet.clipboard", value: AppTab.projects) {
                ProjectsView()
            }
            Tab("Patterns", systemImage: "book.pages", value: AppTab.patterns) {
                PatternsView()
            }
            Tab("Tools", systemImage: "ruler", value: AppTab.tools) {
                ToolsView()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        #if DEBUG
        // Screenshots: `-startTab projects` opens on that tab (launch arguments land in UserDefaults).
        .onAppear {
            if let raw = UserDefaults.standard.string(forKey: "startTab"), let tab = AppTab(rawValue: raw) {
                selection = tab
            }
        }
        #endif
        // Every AsyncImage in the app shares one disk-cached session (see ImageSession).
        .asyncImageURLSession(ImageSession.shared)
    }
}

#Preview {
    MainTabView(user: User(id: "preview", email: "knitter@example.com"))
        .environment(AuthModel(tokens: InMemoryTokenStore()))
        .environment(RowCounting(file: nil) { _, _ in })
        .modelContainer(for: StashYarn.self, inMemory: true)
}
