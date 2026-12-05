import SwiftUI

/// The Projects tab: everything on the needles, planned, paused and finished.
struct ProjectsView: View {
    @Environment(AuthModel.self) private var auth
    @Environment(RowCounting.self) private var counting
    @State private var store = ProjectStore()
    @State private var path: [String] = []
    @State private var isCreating = false

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if let message = store.errorMessage {
                    Section { ErrorRow(message: message) }
                } else if store.isOffline {
                    Section { OfflineNote() }
                }
                ForEach(store.sections) { section in
                    Section {
                        ForEach(section.projects) { project in
                            NavigationLink(value: project.id) {
                                ProjectRow(project: project)
                            }
                        }
                    } header: {
                        SectionHeader(section.status.label)
                    }
                }
            }
            .overlay { emptyState }
            .navigationTitle("Projects")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("New Project", systemImage: "plus") { isCreating = true }
                        .buttonStyle(.glassProminent)
                }
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
                AccountToolbarItem()
            }
            .refreshable { await store.refresh(auth: auth, counting: counting) }
            .task { await store.refresh(auth: auth, counting: counting) }
            .navigationDestination(for: String.self) { id in
                ProjectDetailView(projectID: id, store: store)
            }
            .sheet(isPresented: $isCreating) {
                ProjectEditSheet(mode: .create(ProjectDraft())) { id in
                    Task {
                        await store.refresh(auth: auth, counting: counting)
                        path.append(id)
                    }
                }
            }
        }
    }

    @ViewBuilder private var emptyState: some View {
        if !store.hasLoaded {
            ProgressView()
        } else if store.projects.isEmpty && store.errorMessage == nil {
            ContentUnavailableView {
                Label("No Projects Yet", systemImage: "list.bullet.clipboard")
            } description: {
                Text("Plan something to knit, then add yarn from your stash.")
            } actions: {
                Button("New Project") { isCreating = true }
                    .buttonStyle(.borderedProminent)
            }
        }
    }
}

/// One project in the list: its picture or colors, name, pattern and progress.
struct ProjectRow: View {
    let project: ProjectDTO

    var body: some View {
        HStack(spacing: 14) {
            YarnPhoto(path: project.imageUrl, swatchHexes: project.heroHexes)
                .frame(width: 56, height: 56)
                .clipShape(.rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 4) {
                Text(project.name)
                    .font(.headline)
                if let pattern = project.patternName {
                    Text(pattern)
                        .font(.subheadline)
                        .foregroundStyle(Color.primary.opacity(0.75))
                }
                if project.status != .planned {
                    HStack(spacing: 8) {
                        ProgressView(value: project.progress)
                        Text(project.progress, format: .percent.precision(.fractionLength(0)))
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(Color.primary.opacity(0.75))
                    }
                }
                if let recipient = project.recipient, !recipient.isEmpty {
                    giftLine(recipient)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private func giftLine(_ recipient: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: "gift")
                .accessibilityHidden(true)
            if let gift = project.gift {
                Text("For \(recipient) · \(gift, format: .dateTime.month().day())")
            } else {
                Text("For \(recipient)")
            }
        }
        .font(.footnote)
        .foregroundStyle(Color.primary.opacity(0.75))
    }
}

#Preview {
    ProjectsView().environment(AuthModel(tokens: InMemoryTokenStore()))
        .environment(RowCounting(file: nil) { _, _ in })
}
