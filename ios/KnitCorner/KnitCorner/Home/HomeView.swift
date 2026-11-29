import SwiftUI

/// Temporary home screen: proves the token works by loading `/api/me`.
/// It will become the dashboard (greeting, active projects, recent yarn).
struct HomeView: View {
    let user: User

    @Environment(AuthModel.self) private var auth
    @State private var stats: StashStats?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if let stats {
                        ValueRow(title: "Skeins") { Text(stats.skeins, format: .number) }
                        ValueRow(title: "Yards") {
                            Text(stats.yardage, format: .number.precision(.fractionLength(0)))
                        }
                        ValueRow(title: "Brands") { Text(stats.brands, format: .number) }
                        ValueRow(title: "Active projects") { Text(stats.projects, format: .number) }
                    } else if let errorMessage {
                        ErrorRow(message: errorMessage)
                    } else {
                        ProgressView()
                    }
                } header: {
                    SectionHeader("Your Stash")
                }
            }
            .navigationTitle("Knit Corner")
            .toolbar { AccountToolbarItem() }
            .refreshable { await load() }
            .task { await load() }
        }
    }

    private func load() async {
        do {
            stats = try await auth.api.me().stats
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
            auth.handle(error)
        }
    }
}

#Preview {
    HomeView(user: User(id: "preview", email: "knitter@example.com"))
        .environment(AuthModel(tokens: InMemoryTokenStore()))
}
