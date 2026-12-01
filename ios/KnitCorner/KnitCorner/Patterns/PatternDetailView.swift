import SwiftData
import SwiftUI

/// One pattern: cover, its PDF and link, the details read from it, and stash yarn that would work.
struct PatternDetailView: View {
    let patternID: String
    let store: PatternStore

    @Environment(AuthModel.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @State private var fetched: PatternDTO?
    @State private var loadError: String?
    @State private var actionError: String?
    @State private var isEditing = false
    @State private var isStartingProject = false
    @State private var startedProject = false
    @State private var isConfirmingDelete = false
    @State private var isDeleting = false

    /// The list's copy shows instantly; the fetched one replaces it.
    private var pattern: PatternDTO? { fetched ?? store.pattern(id: patternID) }

    var body: some View {
        Group {
            if let pattern {
                content(pattern)
            } else if let loadError {
                ContentUnavailableView("Couldn't Load Pattern", systemImage: "exclamationmark.triangle",
                                       description: Text(loadError))
            } else {
                ProgressView()
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .task(id: patternID) { await load() }
    }

    private func content(_ pattern: PatternDTO) -> some View {
        List {
            if let actionError {
                Section { ErrorRow(message: actionError) }
            }
            Section {
                header(pattern)
            }
            Section {
                if let pdf = pattern.pdfUrl {
                    NavigationLink {
                        PatternPDFView(patternID: pattern.id, title: pattern.name, path: pdf)
                    } label: {
                        Label("Open PDF", systemImage: "doc.richtext")
                    }
                }
                if let link = pattern.link {
                    Link(destination: link) {
                        Label("Open Pattern Page", systemImage: "safari")
                    }
                }
                Button("Start a Project", systemImage: "plus.circle") { isStartingProject = true }
            }
            detailsSection(pattern)
            if let notes = pattern.notes, !notes.isEmpty {
                Section {
                    Text(notes)
                } header: {
                    SectionHeader("Notes")
                }
            }
            StashMatchesSection(weight: pattern.weight, required: pattern.requiredYardage)
        }
        .navigationTitle(pattern.name)
        .disabled(isDeleting)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                // Label color, like the More button: the accent purple on the glass bar falls
                // under 4.5:1 contrast, filled or not.
                Button("Edit") { isEditing = true }
                    .tint(.primary)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu("More", systemImage: "ellipsis") {
                    Button("Delete Pattern", systemImage: "trash", role: .destructive) {
                        isConfirmingDelete = true
                    }
                }
            }
        }
        .confirmationDialog("Delete \(pattern.name)?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { Task { await delete(pattern) } }
        } message: {
            Text("Its PDF is deleted too. Projects using it keep their yarn and notes. This can't be undone.")
        }
        .sheet(isPresented: $isEditing) {
            PatternEditSheet(mode: .edit(pattern)) { _ in
                Task { await load() }
            }
        }
        .sheet(isPresented: $isStartingProject) {
            ProjectEditSheet(mode: .create(ProjectDraft(pattern: pattern))) { _ in
                startedProject = true
            }
        }
        .alert("Project Started", isPresented: $startedProject) {
            Button("OK") {}
        } message: {
            Text("Find it in the Projects tab, where you can add yarn from your stash.")
        }
    }

    private func header(_ pattern: PatternDTO) -> some View {
        HStack(alignment: .top, spacing: 16) {
            YarnPhoto(path: pattern.coverUrl, swatchHexes: pattern.coverHexes)
                .frame(width: 110, height: 146)
                .clipShape(.rect(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 4) {
                Text(pattern.name).font(.title2.bold())
                if let designer = pattern.designer, !designer.isEmpty {
                    Text(designer)
                        .font(.title3)
                        .foregroundStyle(Color.primary.opacity(0.75))
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func detailsSection(_ pattern: PatternDTO) -> some View {
        let rows: [(LocalizedStringKey, String?)] = [
            ("Yarn weight", pattern.yarnWeight),
            ("Yardage needed", pattern.requiredYardage.map(Yardage.text)),
            ("Needle size", pattern.needleSize),
            ("Gauge", pattern.gauge),
            ("Sizes", pattern.sizes),
            ("Garment type", pattern.garmentType),
            ("Construction", pattern.construction),
            ("Techniques", pattern.techniques),
            ("Recommended yarn", pattern.recommendedYarn),
        ]
        let present = rows.filter { !($0.1 ?? "").isEmpty }
        if !present.isEmpty {
            Section {
                ForEach(present.indices, id: \.self) { i in
                    ValueRow(title: present[i].0) { Text(present[i].1 ?? "") }
                }
            } header: {
                SectionHeader("Details")
            }
        }
    }

    private func load() async {
        do {
            let fresh = try await auth.api.pattern(id: patternID)
            fetched = fresh
            store.replace(fresh)
            loadError = nil
        } catch {
            if pattern == nil { loadError = error.localizedDescription }
            auth.handle(error)
        }
    }

    private func delete(_ pattern: PatternDTO) async {
        isDeleting = true
        do {
            try await auth.api.deletePattern(id: pattern.id)
            PatternPDFCache.remove(patternID: pattern.id)
            store.remove(id: pattern.id)
            dismiss()
        } catch {
            isDeleting = false
            actionError = error.localizedDescription
            auth.handle(error)
        }
    }
}

/// Stash yarn that could make the pattern, as on the website: every yarn of its weight (or all
/// yarn when the pattern doesn't say), most yardage first, with whether the total is enough.
/// Patterns often use several skeins or colors, so no single yarn has to cover it alone.
private struct StashMatchesSection: View {
    let weight: YarnWeight?
    let required: Int?

    @Query private var matches: [StashYarn]

    init(weight: YarnWeight?, required: Int?) {
        self.weight = weight
        self.required = required
        if let name = weight?.rawValue {
            _matches = Query(filter: #Predicate<StashYarn> { $0.weight == name },
                             sort: \StashYarn.totalYardage, order: .reverse)
        } else {
            _matches = Query(sort: \StashYarn.totalYardage, order: .reverse)
        }
    }

    private var available: Int { matches.reduce(0) { $0 + $1.totalYardage } }

    var body: some View {
        Section {
            if matches.isEmpty {
                Text("Nothing in your stash fits yet.")
                    .foregroundStyle(Color.primary.opacity(0.75))
            } else if let required, let fit = Yardage.fit(available: available, required: required) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: fit == .plenty ? "checkmark.circle.fill"
                          : fit == .justEnough ? "exclamationmark.circle.fill" : "xmark.circle.fill")
                        .foregroundStyle(fit == .plenty ? Color.green : fit == .justEnough ? Color.orange : Color.red)
                        .accessibilityHidden(true)
                    Text(Yardage.describe(fit, required: required))
                }
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(matches.prefix(10)) { yarn in
                HStack(spacing: 12) {
                    YarnPhoto(path: yarn.imagePath, swatchHexes: yarn.swatchHexes)
                        .frame(width: 40, height: 40)
                        .clipShape(.rect(cornerRadius: 10))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(yarn.name.headline)
                            .font(.subheadline.weight(.semibold))
                        Text([yarn.name.subtitle, Plural.skeins(yarn.skeins), Yardage.text(yarn.totalYardage)]
                            .filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(Color.primary.opacity(0.75))
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        } header: {
            SectionHeader("From Your Stash")
        } footer: {
            if !matches.isEmpty {
                Text(weight.map { String(localized: "\(Yardage.text(available)) of \($0.rawValue) yarn in your stash.") }
                     ?? String(localized: "\(Yardage.text(available)) of yarn in your stash.")).footerStyle()
            }
        }
    }
}
