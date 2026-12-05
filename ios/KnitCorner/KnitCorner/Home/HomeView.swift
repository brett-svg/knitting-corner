import SwiftData
import SwiftUI

/// The Home tab: what you're knitting, what's coming up, and what's new in the stash.
struct HomeView: View {
    let user: User

    @Environment(AuthModel.self) private var auth
    @Environment(RowCounting.self) private var counting
    @Environment(\.modelContext) private var context
    @State private var projects = ProjectStore()
    @State private var stash = StashStore()
    @State private var stats: StashStats?
    @State private var statsError: String?
    @State private var path: [HomeRoute] = []
    @State private var isAddingYarn = false
    @State private var isCreatingProject = false

    @Query(sort: \StashYarn.addedAt, order: .reverse) private var recentYarn: [StashYarn]

    enum HomeRoute: Hashable {
        case project(String)
        case yarn(String)
        case batches
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    greeting
                }
                .listRowBackground(Color.clear)

                activeSection
                giftsSection
                quickActions
                recentSection
                statsSection
            }
            .navigationTitle("Home")
            .toolbarTitleDisplayMode(.inline)
            .toolbar { AccountToolbarItem() }
            .refreshable { await load() }
            .task { await load() }
            .navigationDestination(for: HomeRoute.self) { route in
                switch route {
                case .project(let id): ProjectDetailView(projectID: id, store: projects)
                case .yarn(let id): YarnDetailView(yarnID: id, store: stash)
                case .batches: BatchListView()
                }
            }
            .sheet(isPresented: $isAddingYarn) {
                AddYarnSheet(locations: stash.locations) {
                    Task { await load() }
                }
            }
            .sheet(isPresented: $isCreatingProject) {
                ProjectEditSheet(mode: .create(ProjectDraft())) { id in
                    Task {
                        await projects.refresh(auth: auth, counting: counting)
                        path.append(.project(id))
                    }
                }
            }
        }
    }

    // MARK: Sections

    private var greeting: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(Self.greeting(for: .now))
                .font(.largeTitle.bold())
            Text(summaryLine)
                .font(.subheadline)
                .foregroundStyle(Color.primary.opacity(0.75))
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var summaryLine: String {
        let active = projects.active.count
        switch active {
        case 0: return String(localized: "Nothing on the needles. Time to cast on?")
        case 1: return String(localized: "One project on the needles.")
        default: return String(localized: "\(active) projects on the needles.")
        }
    }

    @ViewBuilder private var activeSection: some View {
        if !projects.active.isEmpty {
            Section {
                ForEach(projects.active) { project in
                    NavigationLink(value: HomeRoute.project(project.id)) {
                        ProjectRow(project: project)
                    }
                }
            } header: {
                SectionHeader("Continue Knitting")
            }
        } else if let error = projects.errorMessage {
            Section { ErrorRow(message: error) }
        }
    }

    /// Gifts with a date that hasn't passed, soonest first.
    private var upcomingGifts: [ProjectDTO] {
        let today = Calendar.current.startOfDay(for: .now)
        return projects.projects
            .filter { $0.status != .completed && ($0.gift.map { $0 >= today } ?? false) }
            .sorted { ($0.gift ?? .distantFuture) < ($1.gift ?? .distantFuture) }
    }

    @ViewBuilder private var giftsSection: some View {
        if !upcomingGifts.isEmpty {
            Section {
                ForEach(upcomingGifts.prefix(3)) { project in
                    NavigationLink(value: HomeRoute.project(project.id)) {
                        HStack(spacing: 12) {
                            Image(systemName: "gift.fill")
                                .foregroundStyle(.tint)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(project.name).font(.body.weight(.medium))
                                if let gift = project.gift {
                                    Text(giftLine(project, date: gift))
                                        .font(.footnote)
                                        .foregroundStyle(Color.primary.opacity(0.75))
                                }
                            }
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            } header: {
                SectionHeader("Coming Up")
            }
        }
    }

    private func giftLine(_ project: ProjectDTO, date: Date) -> String {
        // Gift days are stored as local noon, so a relative time would read "3 hours ago" by evening.
        let when = Calendar.current.isDateInToday(date)
            ? String(localized: "today")
            : date.formatted(.relative(presentation: .named, unitsStyle: .wide))
        if let recipient = project.recipient, !recipient.isEmpty {
            return String(localized: "For \(recipient), \(when)")
        }
        return when
    }

    private var quickActions: some View {
        Section {
            Button("Add Yarn", systemImage: "camera") { isAddingYarn = true }
            NavigationLink(value: HomeRoute.batches) {
                Label("Count a Batch", systemImage: "camera.on.rectangle")
            }
            Button("New Project", systemImage: "plus.circle") { isCreatingProject = true }
        } header: {
            SectionHeader("Quick Actions")
        }
    }

    @ViewBuilder private var recentSection: some View {
        if !recentYarn.isEmpty {
            Section {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 12) {
                        ForEach(recentYarn.prefix(8)) { yarn in
                            NavigationLink(value: HomeRoute.yarn(yarn.id)) {
                                RecentYarnTile(yarn: yarn)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 4)
                }
                .scrollIndicators(.hidden)
                .listRowInsets(EdgeInsets())
            } header: {
                SectionHeader("Recently Added")
            }
        }
    }

    private var statsSection: some View {
        Section {
            if let stats {
                ValueRow(title: "Skeins") { Text(stats.skeins, format: .number) }
                ValueRow(title: "Total yards") {
                    Text(stats.yardage, format: .number.precision(.fractionLength(0)))
                }
                ValueRow(title: "Brands") { Text(stats.brands, format: .number) }
            } else if let statsError {
                ErrorRow(message: statsError)
            } else {
                ProgressView()
            }
        } header: {
            SectionHeader("Your Stash")
        }
    }

    // MARK: Loading

    private func load() async {
        async let projectsLoad: Void = projects.refresh(auth: auth, counting: counting)
        // The stash refresh uses the SwiftData context, which stays on the main actor.
        await stash.refresh(api: auth.api, context: context, auth: auth)
        do {
            stats = try await auth.api.me().stats
            statsError = nil
        } catch {
            statsError = error.localizedDescription
            auth.handle(error)
        }
        await projectsLoad
    }

    static func greeting(for date: Date) -> String {
        switch Calendar.current.component(.hour, from: date) {
        case 5..<12: String(localized: "Good Morning")
        case 12..<17: String(localized: "Good Afternoon")
        default: String(localized: "Good Evening")
        }
    }
}

/// A recently added yarn: photo or swatch, with its colorway underneath.
private struct RecentYarnTile: View {
    let yarn: StashYarn

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            YarnPhoto(path: yarn.imagePath, swatchHexes: yarn.swatchHexes)
                .frame(width: 96, height: 96)
                .clipShape(.rect(cornerRadius: 14))
            Text(yarn.name.headline)
                .font(.footnote.weight(.medium))
                .lineLimit(2)
                .frame(width: 96, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(yarn.name.spoken)
        .accessibilityAddTraits(.isButton)
    }
}

#Preview {
    HomeView(user: User(id: "preview", email: "knitter@example.com"))
        .environment(AuthModel(tokens: InMemoryTokenStore()))
        .environment(RowCounting(file: nil) { _, _ in })
        .modelContainer(for: StashYarn.self, inMemory: true)
}
