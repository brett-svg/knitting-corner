import SwiftData
import SwiftUI

/// The yarns matching the current filter, shown as a photo grid or a color palette.
///
/// The `@Query` is built in `init` from the filter, so changing a filter rebuilds the query.
/// It reads the on-device copy, so this works offline and updates live after a refresh.
struct StashResults: View {
    let filter: StashFilter
    let layout: StashLayout
    let zoom: Namespace.ID
    var onEdit: (StashYarn) -> Void = { _ in }
    var onDelete: (StashYarn) -> Void = { _ in }
    /// Non-nil while choosing yarn (Select mode): taps tick cards instead of opening them.
    var selection: Binding<Set<String>>?

    /// Stored as a plain `Query` rather than with the `@Query` macro, because the macro needs a
    /// fixed `sectionBy:` and grouping here changes at runtime. SwiftUI still keeps it live.
    private let query: Query<StashYarn, SectionedResults<StashYarn, String>>
    private var sections: SectionedResults<StashYarn, String> { query.wrappedValue }

    init(filter: StashFilter, layout: StashLayout, zoom: Namespace.ID,
         onEdit: @escaping (StashYarn) -> Void = { _ in }, onDelete: @escaping (StashYarn) -> Void = { _ in },
         selection: Binding<Set<String>>? = nil) {
        self.selection = selection
        self.filter = filter
        self.layout = layout
        self.zoom = zoom
        self.onEdit = onEdit
        self.onDelete = onDelete
        query = Query(filter: filter.predicate, sort: filter.sortDescriptors,
                       animation: .default, sectionBy: filter.grouping.sectionKey)
    }

    var body: some View {
        if sections.isEmpty {
            emptyState
        } else {
            switch layout {
            case .grid: grid
            case .palette: palette
            }
        }
    }

    // MARK: Grid

    private var grid: some View {
        LazyVStack(alignment: .leading, spacing: 24, pinnedViews: .sectionHeaders) {
            ForEach(sections) { section in
                Section {
                    // Top-aligned: cards whose text wraps are taller, and centering would stagger the photos.
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 16, alignment: .top)], spacing: 20) {
                        ForEach(section) { yarn in
                            if let selection {
                                selectableCard(yarn, selection: selection)
                            } else {
                                NavigationLink(value: yarn.id) {
                                    YarnCard(yarn: yarn)
                                }
                                .buttonStyle(.plain)
                                .matchedTransitionSource(id: yarn.id, in: zoom)
                                .contextMenu { actions(for: yarn) }
                            }
                        }
                    }
                } header: {
                    if filter.grouping != .none {
                        sectionHeader(section.title, yarns: Array(section))
                    }
                }
            }
        }
        .padding(.horizontal)
    }

    private func sectionHeader(_ key: String, yarns: [StashYarn]) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(SectionTitle.display(key, grouping: filter.grouping))
                .font(.title3.bold())
            Spacer()
            Text(Self.summary(yarns))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(Color.primary.opacity(0.75))
        }
        .padding(.vertical, 8)
        .background(Color(.systemBackground).opacity(0.95))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func selectableCard(_ yarn: StashYarn, selection: Binding<Set<String>>) -> some View {
        let isSelected = selection.wrappedValue.contains(yarn.id)
        return Button {
            if isSelected { selection.wrappedValue.remove(yarn.id) } else { selection.wrappedValue.insert(yarn.id) }
        } label: {
            YarnCard(yarn: yarn)
                .overlay(alignment: .topTrailing) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.title)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(isSelected ? Color.white : Color.white, isSelected ? Brand.accent : Color.black.opacity(0.35))
                        .padding(10)
                        .accessibilityHidden(true)
                }
                .opacity(isSelected ? 1 : 0.85)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Long-press actions on a yarn. VoiceOver offers them in the Actions rotor.
    @ViewBuilder private func actions(for yarn: StashYarn) -> some View {
        Button("Edit", systemImage: "pencil") { onEdit(yarn) }
        Button("Delete", systemImage: "trash", role: .destructive) { onDelete(yarn) }
    }

    // MARK: Palette

    /// Every yarn as a color dot, ordered around the color wheel, ignoring grouping and sort.
    private var palette: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 12)], spacing: 12) {
            ForEach(sections.flatMap { $0 }.sorted { $0.hue < $1.hue }) { yarn in
                NavigationLink(value: yarn.id) {
                    YarnPhoto(path: nil, swatchHexes: yarn.swatchHexes)
                        .aspectRatio(1, contentMode: .fit)
                        .clipShape(.circle)
                        .overlay { Circle().strokeBorder(.primary.opacity(0.1)) }
                }
                .buttonStyle(.plain)
                .matchedTransitionSource(id: yarn.id, in: zoom)
                .contextMenu { actions(for: yarn) }
                .accessibilityLabel(yarn.name.spoken)
            }
        }
        .padding(.horizontal)
    }

    // MARK: Empty

    @ViewBuilder private var emptyState: some View {
        if filter.isFiltering {
            ContentUnavailableView.search(text: filter.search)
                .padding(.top, 40)
        } else {
            ContentUnavailableView {
                Label("No Yarn Yet", systemImage: "basket")
            } description: {
                Text("Yarn you add on the website or by scanning a label shows up here.")
            }
            .padding(.top, 40)
        }
    }

    // MARK: Helpers

    static func summary(_ yarns: [StashYarn]) -> String {
        let skeins = yarns.reduce(0) { $0 + $1.skeins }
        let yards = yarns.reduce(0) { $0 + $1.totalYardage }
        return "\(Plural.skeins(skeins)) · " + Yardage.text(yards)
    }
}
