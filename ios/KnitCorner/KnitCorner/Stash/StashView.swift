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
    @State private var isAddingYarn = false
    @State private var editing: StashYarn?
    @State private var deleting: StashYarn?
    @State private var isSelecting = false
    @State private var selected: Set<String> = []
    @State private var isNamingNewBin = false
    @State private var newBinName = ""
    @State private var isMoving = false
    @State private var isShowingBatches = false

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
                    StashResults(filter: effectiveFilter, layout: isSelecting ? .grid : layout, zoom: zoom,
                                 onEdit: { editing = $0 }, onDelete: { deleting = $0 },
                                 selection: isSelecting ? $selected : nil)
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
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Add Yarn", systemImage: "plus") { isAddingYarn = true }
                        .buttonStyle(.glassProminent)
                }
                AccountToolbarItem()
            }
            .safeAreaInset(edge: .bottom) {
                if isSelecting { moveBar }
            }
            .alert("New Bin", isPresented: $isNamingNewBin) {
                TextField("Name", text: $newBinName)
                Button("Move") {
                    let name = newBinName.trimmingCharacters(in: .whitespaces)
                    Task { await moveToNewBin(named: name) }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("A box, drawer or shelf for the selected yarn.")
            }
            .navigationDestination(isPresented: $isShowingBatches) { BatchListView() }
            .refreshable { await refresh() }
            .task { await refresh() }
            .sheet(isPresented: $isAddingYarn) {
                AddYarnSheet(locations: store.locations) {
                    Task { await refresh() }
                }
            }
            .sheet(item: $editing) { yarn in
                YarnEditSheet(yarn: yarn, locations: store.locations)
            }
            .confirmationDialog("Delete this yarn?", item: $deleting, titleVisibility: .visible) { yarn in
                Button("Delete", role: .destructive) { Task { await delete(yarn) } }
            } message: { yarn in
                Text("\(yarn.name.spoken) will be deleted, along with its place in any projects. This can't be undone.")
            }
            .navigationDestination(for: String.self) { id in
                YarnDetailView(yarnID: id, store: store)
                    .navigationTransition(.zoom(sourceID: id, in: zoom))
            }
        }
    }

    /// Shown in Select mode: how many are chosen, and where to move them.
    private var moveBar: some View {
        HStack(spacing: 12) {
            Button("Done") {
                isSelecting = false
                selected = []
            }
            .buttonStyle(.bordered)
            Text(selected.isEmpty ? String(localized: "Tap yarn to select it") : Plural.yarns(selected.count) + " " + String(localized: "selected"))
                .font(.subheadline.weight(.medium))
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
            if !selected.isEmpty {
                Menu {
                    ForEach(store.locations) { bin in
                        Button(bin.name) { Task { await move(to: bin.id) } }
                    }
                    Button("No Bin", systemImage: "tray") { Task { await move(to: nil) } }
                    Divider()
                    Button("New Bin…", systemImage: "plus") {
                        newBinName = ""
                        isNamingNewBin = true
                    }
                } label: {
                    if isMoving { ProgressView() } else { Label("Move to Bin", systemImage: "shippingbox") }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isMoving)
                .accessibilityIdentifier("moveToBin")
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private func move(to binID: String?) async {
        isMoving = true
        defer { isMoving = false }
        if await store.move(selected, toBin: binID, auth: auth, context: context) {
            selected = []
            isSelecting = false
        }
    }

    private func moveToNewBin(named name: String) async {
        guard !name.isEmpty else { return }
        do {
            let id = try await store.addBin(named: name, auth: auth)
            await move(to: id)
            // If the move failed, the new bin still exists: load it, so trying again picks it
            // instead of making a second one.
            if isSelecting { await store.refresh(api: auth.api, context: context, auth: auth) }
        } catch {
            store.report(error)
            auth.handle(error)
        }
    }

    private var optionsMenu: some View {
        Menu("Sort and Filter", systemImage: "line.3.horizontal.decrease") {
            Button("Count a Batch", systemImage: "camera.on.rectangle") { isShowingBatches = true }
            Button("Select Yarn", systemImage: "checkmark.circle") {
                selected = []
                isSelecting = true
            }
            Divider()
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

    private func delete(_ yarn: StashYarn) async {
        do {
            try await store.delete(yarn.id, api: auth.api, context: context)
        } catch {
            store.report(error)
            auth.handle(error)
        }
    }

    private func refresh() async {
        await store.refresh(api: auth.api, context: context, auth: auth)
    }
}

#Preview {
    StashView()
        .environment(AuthModel(tokens: InMemoryTokenStore()))
        .modelContainer(for: StashYarn.self, inMemory: true)
}
