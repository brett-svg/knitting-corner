import SwiftUI

/// Storage bins: add, rename, delete, and see the yarn filed in each.
struct BinsView: View {
    let store: ToolStore
    @Environment(AuthModel.self) private var auth
    @State private var errorMessage: String?
    @State private var isAdding = false
    @State private var renaming: BinDTO?
    @State private var deleting: BinDTO?
    @State private var nameDraft = ""

    var body: some View {
        List {
            if let errorMessage {
                Section { ErrorRow(message: errorMessage) }
            }
            Section {
                ForEach(store.bins) { bin in
                    NavigationLink {
                        BinDetailView(bin: bin)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: bin.name).font(.body.weight(.medium))
                            Text(bin.yarns.isEmpty ? String(localized: "Empty") : Plural.skeins(bin.skeins))
                                .font(.footnote)
                                .foregroundStyle(Color.primary.opacity(0.75))
                        }
                        .accessibilityElement(children: .combine)
                    }
                    .swipeActions {
                        Button("Delete", systemImage: "trash", role: .destructive) { deleting = bin }
                        Button("Rename", systemImage: "pencil") {
                            nameDraft = bin.name
                            renaming = bin
                        }
                        .tint(.indigo)
                    }
                    .contextMenu {
                        Button("Rename", systemImage: "pencil") {
                            nameDraft = bin.name
                            renaming = bin
                        }
                        Button("Delete", systemImage: "trash", role: .destructive) { deleting = bin }
                    }
                }
            } footer: {
                if !store.bins.isEmpty { Text("Swipe left on a bin to rename or delete it.") }
            }
        }
        .overlay {
            if store.bins.isEmpty {
                ContentUnavailableView {
                    Label("No Bins Yet", systemImage: "shippingbox")
                } description: {
                    Text("Make a bin for each box, drawer or shelf, then file yarn in it.")
                } actions: {
                    Button("Add Bin") { startAdding() }.buttonStyle(.borderedProminent)
                }
            }
        }
        .navigationTitle("Bins")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Add Bin", systemImage: "plus") { startAdding() }
            }
        }
        .alert("New Bin", isPresented: $isAdding) {
            TextField("Name", text: $nameDraft)
            Button("Add") {
                let name = nameDraft
                Task { await add(name) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("A box, drawer or shelf where yarn lives.")
        }
        .alert("Rename Bin", isPresented: isRenaming) {
            TextField("Name", text: $nameDraft)
            Button("Save") {
                // Read these now: closing the alert sets `renaming` to nil before a Task would run.
                let bin = renaming
                let name = nameDraft
                Task { await rename(bin, to: name) }
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Delete this bin?", item: $deleting, titleVisibility: .visible) { bin in
            Button("Delete \(bin.name)", role: .destructive) {
                Task { await change { try await auth.api.deleteBin(id: bin.id) } }
            }
        } message: { _ in
            Text("Yarn in it stays in your stash, without a bin.")
        }
    }

    private var isRenaming: Binding<Bool> {
        Binding { renaming != nil } set: { if !$0 { renaming = nil } }
    }

    private func startAdding() {
        nameDraft = ""
        isAdding = true
    }

    private func add(_ draft: String) async {
        let name = draft.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else {
            errorMessage = String(localized: "A bin needs a name.")
            return
        }
        await change { try await auth.api.addBin(named: name) }
    }

    private func rename(_ bin: BinDTO?, to draft: String) async {
        guard let bin else { return }
        let name = draft.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else {
            errorMessage = String(localized: "A bin needs a name.")
            return
        }
        guard name != bin.name else { return }
        await change { try await auth.api.renameBin(id: bin.id, to: name) }
    }

    private func change(_ work: () async throws -> Void) async {
        errorMessage = await store.perform(auth: auth, work)
    }
}

/// The yarn filed in one bin.
private struct BinDetailView: View {
    let bin: BinDTO

    var body: some View {
        List {
            Section {
                ForEach(Array(bin.yarns.enumerated()), id: \.offset) { _, yarn in
                    VStack(alignment: .leading, spacing: 2) {
                        Text([yarn.brand, yarn.productLine].filter { !$0.isEmpty }.joined(separator: " "))
                            .font(.subheadline.weight(.semibold))
                        Text([yarn.colorway, yarn.weight, Plural.skeins(yarn.skeins)]
                            .filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.footnote)
                            .foregroundStyle(Color.primary.opacity(0.75))
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                }
            } footer: {
                Text("To move yarn between bins, edit it in the Stash tab.")
            }
        }
        .overlay {
            if bin.yarns.isEmpty {
                ContentUnavailableView("Empty Bin", systemImage: "shippingbox",
                                       description: Text("Choose this bin when adding or editing yarn."))
            }
        }
        .navigationTitle(bin.name)
    }
}

/// Pick bins, make a PDF of labels listing what's in each, then print or share it.
struct BinLabelsView: View {
    let store: ToolStore
    @Environment(AuthModel.self) private var auth
    @State private var selection: Set<String> = []
    @State private var pdfURL: URL?
    @State private var isMaking = false
    @State private var errorMessage: String?

    var body: some View {
        List {
            if let errorMessage {
                Section { ErrorRow(message: errorMessage) }
            }
            Section {
                ForEach(store.bins) { bin in
                    Button {
                        if selection.contains(bin.id) { selection.remove(bin.id) } else { selection.insert(bin.id) }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: bin.name).foregroundStyle(Color.primary)
                                Text(bin.yarns.isEmpty ? String(localized: "Empty") : Plural.skeins(bin.skeins))
                                    .font(.footnote)
                                    .foregroundStyle(Color.primary.opacity(0.75))
                            }
                            Spacer()
                            Image(systemName: selection.contains(bin.id) ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(selection.contains(bin.id) ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(0.5)))
                                .accessibilityHidden(true)
                        }
                        .contentShape(.rect)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(selection.contains(bin.id) ? [.isButton, .isSelected] : .isButton)
                }
            } header: {
                SectionHeader("Bins")
            } footer: {
                Text("Each label lists the yarn in that bin. Print on plain paper or label sheets.")
            }
            Section {
                Button {
                    Task { await make() }
                } label: {
                    HStack {
                        Spacer()
                        if isMaking { ProgressView().padding(.trailing, 4) }
                        Text(selection.isEmpty ? "Make Labels for All Bins" : "Make \(selection.count) Labels").bold()
                        Spacer()
                    }
                }
                .disabled(isMaking || store.bins.isEmpty)
                .accessibilityIdentifier("makeLabels")
            }
        }
        .overlay {
            if store.bins.isEmpty {
                ContentUnavailableView("No Bins Yet", systemImage: "shippingbox",
                                       description: Text("Add bins first, then print labels for them."))
            }
        }
        .navigationTitle("Bin Labels")
        .navigationDestination(item: $pdfURL) { url in
            PDFKitView(url: url)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle("Labels")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) { ShareLink(item: url) }
                }
        }
    }

    private func make() async {
        let ids = selection.isEmpty ? store.bins.map(\.id) : Array(selection)
        isMaking = true
        defer { isMaking = false }
        do {
            let data = try await auth.api.binLabelsPDF(binIDs: ids)
            let url = BinLabelsFile.url
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            errorMessage = nil
            pdfURL = url
        } catch {
            errorMessage = error.localizedDescription
            auth.handle(error)
        }
    }
}

/// Where the latest bin-label PDF is kept for viewing and sharing. Removed on sign-out.
enum BinLabelsFile {
    static var url: URL { URL.temporaryDirectory.appending(path: "\(Brand.appName) bin labels.pdf") }
    static func remove() { try? FileManager.default.removeItem(at: url) }
}
