import SwiftUI

/// New Project, or editing one: name, status, pattern, gift details and notes.
/// Yarn is added from the project's own screen.
struct ProjectEditSheet: View {
    enum Mode {
        case create(ProjectDraft)
        case edit(ProjectDTO)
    }

    let mode: Mode
    /// Called with the project's id after a successful save.
    let onSaved: (String) -> Void

    @Environment(AuthModel.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @State private var draft: ProjectDraft
    @State private var patterns: [PatternDTO] = []
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var isConfirmingDiscard = false
    /// A new photo is saved right away, so closing the sheet should still refresh the project.
    @State private var photoChanged = false
    @State private var didSave = false
    private let original: ProjectDraft

    init(mode: Mode, onSaved: @escaping (String) -> Void = { _ in }) {
        self.mode = mode
        self.onSaved = onSaved
        let start = switch mode {
        case .create(let draft): draft
        case .edit(let project): ProjectDraft(project)
        }
        original = start
        _draft = State(initialValue: start)
    }

    private var isNew: Bool { if case .create = mode { true } else { false } }
    private var hasChanges: Bool { isNew ? draft != original : !draft.patch(from: original).isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                if let errorMessage {
                    Section { ErrorRow(message: errorMessage) }
                }
                if case .edit(let project) = mode {
                    PhotoChangeSection(path: project.imageUrl, swatchHexes: project.heroHexes) { jpeg in
                        try await auth.api.uploadProjectPhoto(jpeg, project: project.id)
                        photoChanged = true
                    }
                }
                Section {
                    TextField("Name", text: $draft.name, axis: .vertical)
                        .textInputAutocapitalization(.words)
                        .accessibilityIdentifier("projectName")
                    Picker("Status", selection: $draft.status) {
                        ForEach(ProjectStatus.allCases) { Text($0.label).tag($0) }
                    }
                    Picker("Pattern", selection: $draft.patternID) {
                        Text("None").tag(String?.none)
                        ForEach(patterns) { Text(verbatim: $0.name).tag(Optional($0.id)) }
                        // Keep the current pattern selectable while the list loads.
                        if let id = draft.patternID, !patterns.contains(where: { $0.id == id }),
                           case .edit(let project) = mode, let name = project.patternName {
                            Text(verbatim: name).tag(Optional(id))
                        }
                    }
                } header: {
                    SectionHeader("Project")
                }

                Section {
                    TextField("For (e.g. Mom, myself)", text: $draft.recipient)
                        .textInputAutocapitalization(.words)
                    Toggle("Needed by a date", isOn: $draft.hasGiftDate.animation())
                    if draft.hasGiftDate {
                        DatePicker("Needed by", selection: $draft.giftDate, displayedComponents: .date)
                    }
                } header: {
                    SectionHeader("For Someone?")
                } footer: {
                    Text("Add who it's for, and when it's needed.").footerStyle()
                }

                Section {
                    TextField("Notes", text: $draft.notes, axis: .vertical)
                        .lineLimit(3...10)
                } header: {
                    SectionHeader("Notes")
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(isNew ? "New Project" : "Edit Project")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") {
                        if hasChanges {
                            isConfirmingDiscard = true
                        } else {
                            dismiss()
                        }
                    }
                    .confirmationDialog("Discard your changes?", isPresented: $isConfirmingDiscard) {
                        Button("Discard Changes", role: .destructive) { dismiss() }
                        Button("Keep Editing", role: .cancel) {}
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Button(isNew ? "Create" : "Save", systemImage: "checkmark") {
                            Task { await save() }
                        }
                        .accessibilityIdentifier("saveProject")
                    }
                }
            }
            .task { await loadPatterns() }
        }
        .tint(Brand.accent)
        .interactiveDismissDisabled(hasChanges)
        // A new photo is saved the moment it's picked, so however the sheet closes (Cancel,
        // Discard, a swipe), the project screen must reload to show it.
        .onDisappear {
            if photoChanged, !didSave, case .edit(let project) = mode { onSaved(project.id) }
        }
    }

    private func loadPatterns() async {
        // Optional: without the list the picker still offers "None" and the current pattern.
        patterns = (try? await auth.api.patterns().sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }) ?? []
    }

    private func save() async {
        if let problem = draft.problem {
            errorMessage = problem
            return
        }
        isSaving = true
        defer { isSaving = false }
        do {
            switch mode {
            case .create:
                let id = try await auth.api.createProject(draft.newProject)
                didSave = true
                onSaved(id)
            case .edit(let project):
                let patch = draft.patch(from: original)
                if !patch.isEmpty { try await auth.api.updateProject(id: project.id, patch) }
                didSave = true
                onSaved(project.id)
            }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
            auth.handle(error)
        }
    }
}
