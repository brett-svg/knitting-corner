import SwiftData
import SwiftUI

/// Everything about one yarn: big photo, the label facts, where it's stored,
/// and which projects use it. Reads the offline copy; projects load from the server.
struct YarnDetailView: View {
    let yarnID: String

    @Environment(AuthModel.self) private var auth
    @Query private var matches: [StashYarn]
    @State private var projects: [ProjectSummary]?
    @State private var projectsError: String?

    init(yarnID: String) {
        self.yarnID = yarnID
        _matches = Query(filter: #Predicate<StashYarn> { $0.id == yarnID })
    }

    var body: some View {
        if let yarn = matches.first {
            content(yarn)
        } else {
            ContentUnavailableView("Yarn Not Found", systemImage: "questionmark.circle",
                                   description: Text("It may have been deleted on the website."))
        }
    }

    private func content(_ yarn: StashYarn) -> some View {
        List {
            Section {
                YarnPhoto(path: yarn.imagePath, swatchHexes: yarn.swatchHexes)
                    .aspectRatio(4 / 3, contentMode: .fit)
                    .clipShape(.rect(cornerRadius: 20))
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)

                VStack(alignment: .leading, spacing: 4) {
                    Text(yarn.title.isEmpty ? String(localized: "Unnamed yarn") : yarn.title)
                        .font(.title2.bold())
                    if !yarn.colorway.isEmpty {
                        Text(yarn.colorway)
                            .font(.title3)
                            .foregroundStyle(Color.primary.opacity(0.75))
                    }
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
                    ValueRow(title: "Total") { Text("\(yarn.totalYardage.formatted()) yd") }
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
                        ValueRow(verbatim: project.name) { Text(project.status) }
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
        .navigationTitle(yarn.colorway.isEmpty ? yarn.title : yarn.colorway)
        .navigationBarTitleDisplayMode(.inline)
        .task { await loadProjects() }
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
