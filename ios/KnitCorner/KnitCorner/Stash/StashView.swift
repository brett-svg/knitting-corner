import SwiftData
import SwiftUI

/// The Stash tab: every skein you own, as a photo grid or color palette,
/// with search, weight chips, sorting and grouping.
struct StashView: View {
    @Environment(AuthModel.self) private var auth
    @Environment(\.modelContext) private var context
    @State private var store = StashStore()
    @State private var filter = StashFilter()
    @SceneStorage("stash.layout") private var layout = StashLayout.grid
    @SceneStorage("stash.sort") private var sort = StashSort.recent
    @SceneStorage("stash.grouping") private var grouping = StashGrouping.none
    @Namespace private var zoom

    private var effectiveFilter: StashFilter {
        var f = filter
        f.sort = sort
        f.grouping = layout == .palette ? .none : grouping
        return f
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    WeightChips(selection: $filter.weight)
                    if let message = store.errorMessage {
                        ErrorRow(message: message)
                            .padding(.horizontal)
                    }
                    StashResults(filter: effectiveFilter, layout: layout, zoom: zoom)
                }
                .padding(.bottom, 24)
            }
            .navigationTitle("Stash")
            // Always shown: search is the fastest way to find a skein.
            .searchable(text: $filter.search,
                        placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Search yarn")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(layout == .grid ? "Show Palette" : "Show Photos",
                           systemImage: layout == .grid ? "paintpalette" : "square.grid.2x2") {
                        withAnimation { layout = layout == .grid ? .palette : .grid }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    optionsMenu
                }
                AccountToolbarItem()
            }
            .refreshable { await refresh() }
            .task { await refresh() }
            .navigationDestination(for: String.self) { id in
                YarnDetailView(yarnID: id)
                    .navigationTransition(.zoom(sourceID: id, in: zoom))
            }
        }
    }

    private var optionsMenu: some View {
        Menu("Sort and Filter", systemImage: "line.3.horizontal.decrease") {
            Picker("Sort By", selection: $sort) {
                ForEach(StashSort.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.menu)
            if layout == .grid {
                Picker("Group By", selection: $grouping) {
                    ForEach(StashGrouping.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.menu)
            }
            Picker("Show", selection: $filter.availability) {
                ForEach(StashAvailability.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.menu)
        }
    }

    private func refresh() async {
        await store.refresh(api: auth.api, context: context, auth: auth)
    }
}

/// Horizontally scrolling weight filter: All, Lace … Bulky.
private struct WeightChips: View {
    @Binding var selection: YarnWeight?

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                chip(String(localized: "All"), isSelected: selection == nil) { selection = nil }
                ForEach(YarnWeight.allCases) { weight in
                    chip(weight.rawValue, isSelected: selection == weight) {
                        selection = selection == weight ? nil : weight
                    }
                }
            }
            .padding(.horizontal)
        }
        .scrollIndicators(.hidden)
    }

    private func chip(_ title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        let button = Button(action: { withAnimation(.snappy) { action() } }) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .frame(minHeight: 32)
        }
        .buttonBorderShape(.capsule)
        .accessibilityAddTraits(isSelected ? .isSelected : [])

        return Group {
            if isSelected {
                button.buttonStyle(.borderedProminent)
            } else {
                button.buttonStyle(.bordered)
            }
        }
    }
}

#Preview {
    StashView()
        .environment(AuthModel(tokens: InMemoryTokenStore()))
        .modelContainer(for: StashYarn.self, inMemory: true)
}
