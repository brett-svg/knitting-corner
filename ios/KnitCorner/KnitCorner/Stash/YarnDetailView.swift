import SwiftData
import SwiftUI

/// Everything about one yarn: big photo, the label facts, where it's stored,
/// and which projects use it. Reads the offline copy; projects load from the server.
/// Edit opens `YarnEditSheet`; Delete is in the More menu.
struct YarnDetailView: View {
    let yarnID: String
    let store: StashStore

    @Environment(AuthModel.self) private var auth
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var matches: [StashYarn]
    @State private var projects: [ProjectSummary]?
    @State private var projectsError: String?
    @State private var isEditing = false
    @State private var isConfirmingDelete = false
    @State private var isDeleting = false
    @State private var deleteError: String?

    init(yarnID: String, store: StashStore) {
        self.yarnID = yarnID
        self.store = store
        _matches = Query(filter: #Predicate<StashYarn> { $0.id == yarnID })
    }

    var body: some View {
        if let yarn = matches.first {
            content(yarn)
        } else if isDeleting {
            // Gone from the phone while the screen slides away; don't flash "Not Found".
            Color.clear
        } else {
            ContentUnavailableView("Yarn Not Found", systemImage: "questionmark.circle",
                                   description: Text("It may have been deleted on the website."))
        }
    }

    private func content(_ yarn: StashYarn) -> some View {
        List {
            if let deleteError {
                Section { ErrorRow(message: deleteError) }
            }
            Section {
                YarnPhoto(path: yarn.imagePath, swatchHexes: yarn.swatchHexes)
                    .aspectRatio(4 / 3, contentMode: .fit)
                    .clipShape(.rect(cornerRadius: 20))
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)

                VStack(alignment: .leading, spacing: 4) {
                    if !yarn.name.subtitle.isEmpty {
                        Text(yarn.name.subtitle.uppercased())
                            .font(.footnote.weight(.semibold))
                            .tracking(1.5)
                            .foregroundStyle(Color.primary.opacity(0.75))
                    }
                    Text(yarn.name.headline)
                        .font(.title.bold())
                    if yarn.reserved {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Image(systemName: "bookmark.fill")
                                .foregroundStyle(.tint)
                                .accessibilityHidden(true)
                            Text("Reserved for a project")
                        }
                        .font(.subheadline)
                        .padding(.top, 4)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .listRowInsets(EdgeInsets(top: 8, leading: 4, bottom: 8, trailing: 4))
                .listRowBackground(Color.clear)
                .accessibilityElement(children: .combine)
            }

            Section {
                ValueRow(title: "Skeins") { Text(yarn.skeins, format: .number) }
                if yarn.totalYardage > 0 {
                    ValueRow(title: "Total") { Text(Yardage.text(yarn.totalYardage)) }
                }
                if !yarn.weight.isEmpty { ValueRow(title: "Weight") { Text(yarn.weight) } }
                if !yarn.fiber.isEmpty { ValueRow(title: "Fiber") { Text(yarn.fiber) } }
            } header: {
                SectionHeader("At a Glance")
            }

            Section {
                if yarn.yardage > 0 { ValueRow(title: "Yards") { Text(yarn.yardage, format: .number) } }
                if yarn.meters > 0 { ValueRow(title: "Meters") { Text(yarn.meters, format: .number) } }
                if yarn.skeinGrams > 0 { ValueRow(title: "Grams") { Text(yarn.skeinGrams, format: .number) } }
                if !yarn.dyeLot.isEmpty { ValueRow(title: "Dye lot") { Text(yarn.dyeLot) } }
            } header: {
                SectionHeader("Per Skein")
            }

            Section {
                NavigationLink {
                    WhatCanIMakeView(startingYarnID: yarn.id)
                } label: {
                    Label("What Can I Make With This?", systemImage: "sparkles")
                }
            }

            Section {
                ValueRow(title: "Bin") {
                    Text(yarn.locationName.isEmpty ? String(localized: "Not in a bin") : yarn.locationName)
                }
                if yarn.addedAt != .distantPast {
                    ValueRow(title: "Added") { Text(yarn.addedAt, format: .dateTime.month().day().year()) }
                }
            } header: {
                SectionHeader("Storage")
            }

            if let notes = yarn.notes, !notes.isEmpty {
                Section {
                    Text(notes)
                } header: {
                    SectionHeader("Notes")
                }
            }

            Section {
                if let projects {
                    if projects.isEmpty {
                        Text("Not used in any projects yet.")
                            .foregroundStyle(Color.primary.opacity(0.75))
                    }
                    ForEach(projects) { project in
                        ValueRow(verbatim: project.name) {
                            if let status = ProjectStatus(rawValue: project.status) {
                                Text(status.label)
                            } else {
                                Text(project.status)
                            }
                        }
                    }
                } else if let projectsError {
                    ErrorRow(message: projectsError)
                } else {
                    ProgressView()
                }
            } header: {
                SectionHeader("Projects")
            }
        }
        .navigationTitle(yarn.name.headline)
        .navigationBarTitleDisplayMode(.inline)
        .task { await loadProjects() }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                // Label color, like the More button: the accent purple on the glass bar falls
                // under 4.5:1 contrast, filled or not.
                Button("Edit") { isEditing = true }
                    .tint(.primary)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu("More", systemImage: "ellipsis") {
                    Button("Delete Yarn", systemImage: "trash", role: .destructive) {
                        isConfirmingDelete = true
                    }
                }
            }
        }
        .confirmationDialog(deleteTitle(yarn), isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { Task { await delete() } }
        } message: {
            Text(deleteMessage)
        }
        .sheet(isPresented: $isEditing) {
            YarnEditSheet(yarn: yarn, locations: store.locations)
        }
        .disabled(isDeleting)
    }

    private func deleteTitle(_ yarn: StashYarn) -> String {
        let name = yarn.name.spoken
        return String(localized: "Delete \(name.isEmpty ? String(localized: "this yarn") : name)?")
    }

    private var deleteMessage: String {
        let count = projects?.count ?? 0
        return count == 0
            ? String(localized: "This can't be undone.")
            : String(localized: "It's also removed from \(Plural.projects(count)). This can't be undone.")
    }

    private func delete() async {
        isDeleting = true
        do {
            try await store.delete(yarnID, api: auth.api, context: context)
            dismiss()
        } catch {
            isDeleting = false
            deleteError = error.localizedDescription
            auth.handle(error)
        }
    }

    private func loadProjects() async {
        do {
            projects = try await auth.api.yarn(id: yarnID).projects
            projectsError = nil
        } catch {
            projectsError = error.localizedDescription
            auth.handle(error)
        }
    }
}
