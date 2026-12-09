import SwiftData
import SwiftUI

/// One project: status and progress you can change in place, its pattern and gift details,
/// and the stash yarn set aside for it.
struct ProjectDetailView: View {
    let projectID: String
    let store: ProjectStore

    @Environment(AuthModel.self) private var auth
    @Environment(RowCounting.self) private var counting
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var detail: ProjectDetailResponse?
    @State private var loadError: String?
    @State private var actionError: String?
    @State private var progress = 0.0
    @State private var isEditing = false
    @State private var isAddingYarn = false
    @State private var isConfirmingDelete = false
    @State private var isWorking = false
    @State private var isCounting = false
    @State private var isUsingUpYarn = false
    /// The project's photo, fetched once for the share card.
    @State private var sharePhoto: Data?

    var body: some View {
        Group {
            if let detail {
                content(detail.project, yarns: detail.yarns)
            } else if let loadError {
                ContentUnavailableView {
                    Label("Couldn't Load Project", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(loadError)
                } actions: {
                    Button("Try Again") { Task { await load() } }
                }
            } else {
                ProgressView()
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        // Lives here, not on the content, so it runs once per screen (see CLAUDE.md about Group).
        .task(id: projectID) { await load() }
    }

    private func content(_ project: ProjectDTO, yarns: [YarnDTO]) -> some View {
        List {
            if let actionError {
                Section { ErrorRow(message: actionError) }
            }

            Section {
                YarnPhoto(path: project.imageUrl, swatchHexes: project.heroHexes)
                    .frame(height: 140)
                    .clipShape(.rect(cornerRadius: 20))
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                VStack(alignment: .leading, spacing: 4) {
                    Text(project.name).font(.title2.bold())
                    if let pattern = project.patternName {
                        Text(pattern)
                            .font(.title3)
                            .foregroundStyle(Color.primary.opacity(0.75))
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .listRowInsets(EdgeInsets(top: 8, leading: 4, bottom: 8, trailing: 4))
                .listRowBackground(Color.clear)
                .accessibilityElement(children: .combine)
            }

            Section {
                Picker("Status", selection: statusBinding(project)) {
                    ForEach(ProjectStatus.allCases) { status in
                        Label(status.label, systemImage: status.systemImage).tag(status)
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    ValueRow(title: "Progress") {
                        Text(progress, format: .percent.precision(.fractionLength(0)))
                            .monospacedDigit()
                    }
                    Slider(value: $progress, in: 0...1, step: 0.05) {
                        Text("Progress")
                    } onEditingChanged: { editing in
                        if !editing { Task { await saveProgress(project) } }
                    }
                    .accessibilityValue(Text(progress, format: .percent.precision(.fractionLength(0))))
                }
            } header: {
                SectionHeader("Status")
            }

            if project.status != .completed {
                Section {
                    if let patternID = project.patternId {
                        NavigationLink {
                            KnitFromPatternView(project: project, patternID: patternID)
                        } label: {
                            Label("Knit from Pattern", systemImage: "doc.text.magnifyingglass")
                        }
                        .accessibilityIdentifier("knitFromPattern")
                    }
                    Button {
                        isCounting = true
                    } label: {
                        HStack {
                            Label("Row Counter", systemImage: "number")
                            Spacer()
                            Text("Row \(counting.rows(for: project.id, server: project.rowCount))")
                                .monospacedDigit()
                                .foregroundStyle(Color.primary.opacity(0.75))
                        }
                    }
                    .accessibilityIdentifier("rowCounter")
                }
            }

            if project.recipient != nil || project.gift != nil || project.finished != nil {
                Section {
                    if let recipient = project.recipient, !recipient.isEmpty {
                        ValueRow(title: "For") { Text(recipient) }
                    }
                    if let gift = project.gift {
                        ValueRow(title: "Needed by") { Text(gift, format: .dateTime.month().day().year()) }
                    }
                    if let finished = project.finished {
                        ValueRow(title: "Finished") { Text(finished, format: .dateTime.month().day().year()) }
                    }
                } header: {
                    SectionHeader("Details")
                }
            }

            if let notes = project.notes, !notes.isEmpty {
                Section {
                    Text(notes)
                } header: {
                    SectionHeader("Notes")
                }
            }

            yarnSection(project, yarns: yarns)
        }
        .navigationTitle(project.name)
        .disabled(isWorking)
        .task(id: project.imageUrl) {
            if let path = project.imageUrl { sharePhoto = try? await auth.api.downloadData(path: path) }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: SharedProjectImage(project: project, yarnNames: yarns.map(\.name.headline),
                                                   photoData: sharePhoto),
                          preview: SharePreview(project.name, image: Image(systemName: "photo"))) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .tint(.primary)
                .accessibilityIdentifier("shareProject")
            }
            ToolbarItem(placement: .topBarTrailing) {
                // Label color, like the More button: the accent purple on the glass bar falls
                // under 4.5:1 contrast, filled or not.
                Button("Edit") { isEditing = true }
                    .tint(.primary)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu("More", systemImage: "ellipsis") {
                    Button("Delete Project", systemImage: "trash", role: .destructive) {
                        isConfirmingDelete = true
                    }
                }
            }
        }
        .confirmationDialog("Delete \(project.name)?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { Task { await delete(project) } }
        } message: {
            Text("Its yarn stays in your stash. This can't be undone.")
        }
        .sheet(isPresented: $isEditing) {
            ProjectEditSheet(mode: .edit(project)) { _ in
                Task { await reload() }
            }
        }
        .fullScreenCover(isPresented: $isCounting) {
            RowCounterView(project: project) { _ in Task { await reload() } }
        }
        .sheet(isPresented: $isUsingUpYarn) {
            UseUpYarnSheet(projectID: project.id, yarns: yarns) { Task { await reload() } }
        }
        .sheet(isPresented: $isAddingYarn) {
            StashYarnPicker(excluding: Set(project.yarnIds)) { ids in
                Task { await addYarns(ids, to: project) }
            }
        }
    }

    private func yarnSection(_ project: ProjectDTO, yarns: [YarnDTO]) -> some View {
        Section {
            ForEach(yarns) { yarn in
                ProjectYarnRow(yarn: yarn)
                    .swipeActions {
                        Button("Remove", systemImage: "minus.circle", role: .destructive) {
                            Task { await removeYarn(yarn, from: project) }
                        }
                    }
                    .accessibilityAction(named: "Remove from project") {
                        Task { await removeYarn(yarn, from: project) }
                    }
            }
            if project.status == .completed && !yarns.isEmpty && project.yarnUsed != true {
                Button("Take Used Yarn Out of Stash…", systemImage: "basket") { isUsingUpYarn = true }
            }
            Button("Add Yarn from Stash", systemImage: "plus.circle") { isAddingYarn = true }
        } header: {
            HStack(alignment: .firstTextBaseline) {
                SectionHeader("Yarn")
                Spacer()
                if !yarns.isEmpty {
                    Text(Yardage.text(yarns.reduce(0) { $0 + $1.yardage * $1.skeins }))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(Color.primary.opacity(0.75))
                }
            }
        } footer: {
            let total = yarns.reduce(0) { $0 + $1.yardage * $1.skeins }
            VStack(alignment: .leading, spacing: 4) {
                if let required = project.patternYardage,
                   let fit = Yardage.fit(available: total, required: required) {
                    Text(Yardage.describe(fit, required: required))
                }
                if project.status == .active && !yarns.isEmpty {
                    Text("Yarn for a project on the needles is marked reserved in your stash.")
                }
            }
            .footerStyle()
        }
    }

    // MARK: Actions

    private func load() async {
        do {
            let fresh = try await auth.api.project(id: projectID)
            detail = fresh
            progress = fresh.project.progress
            loadError = nil
        } catch {
            if detail == nil { loadError = error.localizedDescription } else { actionError = error.localizedDescription }
            auth.handle(error)
        }
    }

    /// After a change: this screen and the list behind it.
    private func reload() async {
        await load()
        if let project = detail?.project { store.replace(project) }
        await store.refresh(auth: auth, counting: counting)
        // Status and yarn changes flip yarns' "reserved" flags on the server.
        await StashStore().refresh(api: auth.api, context: context, auth: auth)
    }

    private func perform(_ work: () async throws -> Void) async {
        isWorking = true
        defer { isWorking = false }
        do {
            try await work()
            actionError = nil
        } catch {
            actionError = error.localizedDescription
            auth.handle(error)
        }
        await reload()
    }

    private func statusBinding(_ project: ProjectDTO) -> Binding<ProjectStatus> {
        Binding {
            project.status
        } set: { status in
            Task {
                await perform {
                    var patch = FieldPatch()
                    patch.set("status", .text(status.rawValue))
                    // Finishing means done: fill the progress bar.
                    if status == .completed {
                        patch.set("progress", .decimal(1))
                        patch.set("finishedOn", .text(DayFormat.string(from: .now)))
                    }
                    try await auth.api.updateProject(id: project.id, patch)
                }
                // Just finished, with yarn on it: offer to take what was used out of the stash.
                if status == .completed, actionError == nil, !(detail?.yarns.isEmpty ?? true),
                   detail?.project.yarnUsed != true {
                    isUsingUpYarn = true
                }
            }
        }
    }

    private func saveProgress(_ project: ProjectDTO) async {
        guard abs(progress - project.progress) > 0.001 else { return }
        await perform {
            var patch = FieldPatch()
            patch.set("progress", .decimal(progress))
            try await auth.api.updateProject(id: project.id, patch)
        }
    }

    private func addYarns(_ ids: [String], to project: ProjectDTO) async {
        await perform {
            for id in ids { try await auth.api.addYarn(id, toProject: project.id) }
        }
    }

    private func removeYarn(_ yarn: YarnDTO, from project: ProjectDTO) async {
        await perform { try await auth.api.removeYarn(yarn.id, fromProject: project.id) }
    }

    private func delete(_ project: ProjectDTO) async {
        isWorking = true
        do {
            try await auth.api.deleteProject(id: project.id)
            store.remove(id: project.id)
            counting.forget(project.id)
            LiveCounter.end(projectID: project.id)
            await StashStore().refresh(api: auth.api, context: context, auth: auth)
            dismiss()
        } catch {
            isWorking = false
            actionError = error.localizedDescription
            auth.handle(error)
        }
    }
}

/// A yarn allocated to a project.
private struct ProjectYarnRow: View {
    let yarn: YarnDTO

    var body: some View {
        HStack(spacing: 12) {
            YarnPhoto(path: yarn.imageUrl, swatchHexes: Swatch.hexes(fromCSS: yarn.swatch))
                .frame(width: 44, height: 44)
                .clipShape(.rect(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(yarn.name.headline)
                    .font(.subheadline.weight(.semibold))
                Text([yarn.name.subtitle, Plural.skeins(yarn.skeins), yarn.weight]
                    .filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.footnote)
                    .foregroundStyle(Color.primary.opacity(0.75))
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
