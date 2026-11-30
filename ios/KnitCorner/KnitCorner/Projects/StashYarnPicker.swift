import SwiftData
import SwiftUI

/// Pick yarn from the stash (the phone's offline copy) for a project. Several at once.
struct StashYarnPicker: View {
    let excluding: Set<String>
    let onPick: ([String]) -> Void

    @Environment(\.dismiss) private var dismiss
    @Query(sort: [SortDescriptor(\StashYarn.brand), SortDescriptor(\StashYarn.colorway)])
    private var stash: [StashYarn]
    @State private var search = ""
    @State private var selection: Set<String> = []

    private var candidates: [StashYarn] {
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        return stash.filter { yarn in
            !excluding.contains(yarn.id) && (query.isEmpty || yarn.searchText.contains(query))
        }
    }

    var body: some View {
        NavigationStack {
            List(candidates) { yarn in
                Button {
                    if selection.contains(yarn.id) { selection.remove(yarn.id) } else { selection.insert(yarn.id) }
                } label: {
                    PickerYarnRow(yarn: yarn, isSelected: selection.contains(yarn.id))
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(selection.contains(yarn.id) ? [.isButton, .isSelected] : .isButton)
            }
            .overlay {
                if candidates.isEmpty {
                    if search.isEmpty {
                        ContentUnavailableView("No Yarn to Add", systemImage: "basket",
                                               description: Text("Yarn in your stash shows up here."))
                    } else {
                        ContentUnavailableView.search(text: search)
                    }
                }
            }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search yarn")
            .navigationTitle("Add Yarn")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(selection.isEmpty ? "Done" : "Add \(selection.count)") {
                        if !selection.isEmpty { onPick(Array(selection)) }
                        dismiss()
                    }
                    .accessibilityIdentifier("addPickedYarn")
                }
            }
        }
        .tint(Brand.accent)
    }
}

private struct PickerYarnRow: View {
    let yarn: StashYarn
    let isSelected: Bool

    private var detail: String {
        [yarn.colorway, Plural.skeins(yarn.skeins), yarn.weight].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 12) {
            YarnPhoto(path: yarn.imagePath, swatchHexes: yarn.swatchHexes)
                .frame(width: 44, height: 44)
                .clipShape(.rect(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(yarn.title.isEmpty ? String(localized: "Unnamed yarn") : yarn.title)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(Color.primary.opacity(0.75))
                if yarn.reserved {
                    Text("Reserved for another project")
                        .font(.footnote)
                        .foregroundStyle(Color.primary.opacity(0.75))
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer()
            checkmark
        }
        .contentShape(.rect)
    }

    @ViewBuilder private var checkmark: some View {
        if isSelected {
            Image(systemName: "checkmark.circle.fill").font(.title3).foregroundStyle(.tint)
                .accessibilityHidden(true)
        } else {
            Image(systemName: "circle").font(.title3).foregroundStyle(Color.primary.opacity(0.5))
                .accessibilityHidden(true)
        }
    }
}
