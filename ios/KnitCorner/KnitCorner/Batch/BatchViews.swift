import PhotosUI
import SwiftData
import SwiftUI

/// A newly created batch to open.
struct BatchRoute: Hashable {
    let id: String
}

/// "Count a Batch": photograph many skeins in a row, let the server read them, review, then add
/// them all to the stash. Batches live on the server, so one started on the website shows here.
struct BatchListView: View {
    @Environment(AuthModel.self) private var auth
    @State private var batches: [BatchDTO]?
    @State private var errorMessage: String?
    @State private var opened: BatchRoute?
    @State private var isCreating = false
    @State private var bins: [StorageLocationDTO] = []
    @State private var isChoosingBin = false

    var body: some View {
        List {
            Section {
                Text("Snap every skein, one after another, with no typing. Labels are read while you keep going; review them at the end and add them all at once.")
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    // With bins, ask where this haul is going; without, just start.
                    guard !isCreating else { return }
                    if bins.isEmpty { Task { await create(bin: nil) } } else { isChoosingBin = true }
                } label: {
                    HStack {
                        Label("New Batch", systemImage: "plus.circle.fill")
                        if isCreating { Spacer(); ProgressView() }
                    }
                }
                .accessibilityIdentifier("newBatch")
            }
            if let errorMessage { Section { ErrorRow(message: errorMessage) } }
            if let batches, !batches.isEmpty {
                Section {
                    ForEach(batches) { batch in
                        // A destination link, not a value: the Home and Stash stacks route their own types.
                        NavigationLink {
                            BatchSessionView(batchID: batch.id)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(batch.name).font(.body.weight(.medium))
                                Text(batch.isCommitted
                                     ? String(localized: "Added to stash · \(Plural.skeins(batch.skeins))")
                                     : String(localized: "In progress · \(Plural.skeins(batch.skeins))"))
                                    .font(.footnote)
                                    .foregroundStyle(Color.primary.opacity(0.75))
                            }
                            .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                } header: {
                    SectionHeader("Batches")
                }
            } else if batches == nil, errorMessage == nil {
                ProgressView()
            }
        }
        .navigationTitle("Count a Batch")
        .navigationDestination(item: $opened) { BatchSessionView(batchID: $0.id) }
        .task { await load() }
        .refreshable { await load() }
        .confirmationDialog("Where is this yarn going?", isPresented: $isChoosingBin, titleVisibility: .visible) {
            ForEach(bins) { bin in
                Button(bin.name) { Task { await create(bin: bin.id) } }
            }
            Button("Decide for Each Skein") { Task { await create(bin: nil) } }
        } message: {
            Text("Every skein you snap goes in this bin. You can still change one when you check it.")
        }
    }

    private func load() async {
        do {
            batches = try await auth.api.batches()
            bins = ((try? await auth.api.bins()) ?? []).map { StorageLocationDTO(id: $0.id, name: $0.name) }
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
            auth.handle(error)
        }
    }

    private func create(bin: String?) async {
        isCreating = true
        defer { isCreating = false }
        do {
            let id = try await auth.api.createBatch(defaultBin: bin)
            await load()
            opened = BatchRoute(id: id)
        } catch {
            errorMessage = error.localizedDescription
            auth.handle(error)
        }
    }
}

/// One batch: capture, watch labels get read, review, and add to the stash.
struct BatchSessionView: View {
    let batchID: String

    @Environment(AuthModel.self) private var auth
    @Environment(\.modelContext) private var context
    @State private var batch: BatchDTO?
    @State private var items: [BatchItemDTO] = []
    @State private var errorMessage: String?
    @State private var isShowingCamera = false
    @State private var isShowingLibrary = false
    @State private var libraryItem: PhotosPickerItem?
    @State private var uploading = 0
    @State private var editing: BatchItemDTO?
    @State private var isCommitting = false
    @State private var result: BatchCommitResult?
    @State private var bins: [StorageLocationDTO] = []

    private var active: [BatchItemDTO] { items.filter { $0.status != .discarded } }
    /// Still to review: not discarded, not already in the stash.
    private var reviewable: [BatchItemDTO] { active.filter { $0.status != .committed } }
    /// Read and worth adding as they are. Ones the reader couldn't make out need a look first.
    private var ready: [BatchItemDTO] { items.filter { $0.status == .extracted && $0.hasUsableLabel } }
    private var accepted: [BatchItemDTO] { items.filter { $0.status == .accepted } }
    private var isReadingAny: Bool { uploading > 0 || items.contains { $0.status.isReading } }

    var body: some View {
        List {
            if let errorMessage { Section { ErrorRow(message: errorMessage) } }
            if batch?.isCommitted == false { captureSection }
            if !active.isEmpty { itemsSection }
            if batch?.isCommitted == false, !active.isEmpty { commitSection }
        }
        .navigationTitle(batch?.name ?? String(localized: "Batch"))
        .navigationBarTitleDisplayMode(.inline)
        .overlay {
            if batch != nil, active.isEmpty, batch?.isCommitted == false, uploading == 0 {
                ContentUnavailableView("No Skeins Yet", systemImage: "camera",
                                       description: Text("Tap Snap a Skein and photograph a label."))
            }
        }
        // Refresh while labels are being read.
        .task(id: batchID) {
            bins = ((try? await auth.api.bins()) ?? []).map { StorageLocationDTO(id: $0.id, name: $0.name) }
            await load()
            // Quick while labels are being read, slow otherwise, and not at all once it's all in the stash.
            while !Task.isCancelled, batch?.isCommitted != true {
                try? await Task.sleep(for: .seconds(isReadingAny ? 2.5 : 20))
                await load()
            }
        }
        .fullScreenCover(isPresented: $isShowingCamera) {
            CameraPicker { image in Task { await add(image) } }.ignoresSafeArea()
        }
        .photosPicker(isPresented: $isShowingLibrary, selection: $libraryItem, matching: .images)
        .onChange(of: libraryItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    await add(image)
                }
                libraryItem = nil
            }
        }
        .sheet(item: $editing) { item in
            BatchItemSheet(batchID: batchID, item: item, bins: bins) { Task { await load() } }
        }
        .alert("Added to Your Stash", isPresented: Binding(get: { result != nil }, set: { if !$0 { result = nil } })) {
            Button("OK") {}
        } message: {
            if let result {
                if result.skipped > 0 {
                    Text("\(Plural.yarns(result.inserted)) added, \(Plural.yarns(result.merged)) merged into yarn you had. \(Plural.skeins(result.skipped)) couldn't be added: tap them to fill in what the label says.")
                } else {
                    Text("\(Plural.yarns(result.inserted)) added, \(Plural.yarns(result.merged)) merged into yarn you had.")
                }
            }
        }
        .sensoryFeedback(.success, trigger: result != nil) { _, new in new }
    }

    // MARK: Sections

    private var captureSection: some View {
        Section {
            Button {
                if CameraPicker.isAvailable { isShowingCamera = true } else { isShowingLibrary = true }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "camera.fill").accessibilityHidden(true)
                    Text("Snap a Skein")
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 50)
                .padding(.vertical, 6)
                .background(Brand.accent, in: .capsule)
                .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            .accessibilityIdentifier("snapSkein")

            // One line when both fit; stacked at large text sizes.
            ViewThatFits(in: .horizontal) {
                HStack { sameAsLast; Spacer(); fromLibrary }
                VStack(alignment: .leading, spacing: 16) { sameAsLast; fromLibrary }
            }
            if uploading > 0 {
                HStack(spacing: 8) { ProgressView(); Text("Uploading \(uploading)…") }
            }
        } footer: {
            Text("Same as Last +1 adds a skein to the last one, for repeats of the same yarn.").footerStyle()
        }
    }

    @ViewBuilder private var sameAsLast: some View {
        if let last = reviewable.last {
            Button {
                Task { await update(last, BatchItemUpdate(incrementSkeins: 1)) }
            } label: {
                iconText("Same as Last +1", "plus.square.on.square")
            }
            .buttonStyle(.borderless)
        }
    }

    @ViewBuilder private var fromLibrary: some View {
        if CameraPicker.isAvailable {
            Button { isShowingLibrary = true } label: { iconText("From Library", "photo.on.rectangle") }
                .buttonStyle(.borderless)
        }
    }

    private func iconText(_ title: LocalizedStringKey, _ symbol: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).accessibilityHidden(true)
            Text(title).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var itemsSection: some View {
        Section {
            ForEach(active) { item in
                Button { if !item.status.isReading && item.status != .committed { editing = item } } label: {
                    BatchItemRow(item: item)
                }
                .buttonStyle(.plain)
                .disabled(item.status == .committed)
                .swipeActions(edge: .leading) {
                    // Only ones read well enough to add; the rest open for a look instead.
                    if item.status == .extracted && item.hasUsableLabel {
                        Button("Accept", systemImage: "checkmark") {
                            Task { await update(item, BatchItemUpdate(status: "accepted")) }
                        }
                        .tint(.green)
                    }
                }
                .swipeActions(edge: .trailing) {
                    if batch?.isCommitted == false, item.status != .committed {
                        Button("Discard", systemImage: "trash", role: .destructive) {
                            Task { await update(item, BatchItemUpdate(status: "discarded")) }
                        }
                    }
                }
            }
        } header: {
            HStack {
                SectionHeader("Skeins")
                Spacer()
                Text("\(accepted.count) of \(reviewable.count) accepted")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(Color.primary.opacity(0.75))
            }
        } footer: {
            Text("Tap one to check or fix it. Swipe right to accept, left to discard.").footerStyle()
        }
    }

    private var commitSection: some View {
        Section {
            if !ready.isEmpty {
                Button {
                    Task {
                        for item in ready { await update(item, BatchItemUpdate(status: "accepted"), reload: false) }
                        await load()
                    }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "checkmark.circle").accessibilityHidden(true)
                        Text("Accept All \(ready.count) Ready")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Button {
                Task { await commit() }
            } label: {
                HStack {
                    Spacer()
                    if isCommitting { ProgressView().padding(.trailing, 4) }
                    Text(accepted.isEmpty ? "Accept Skeins to Add Them" : "Add \(Plural.skeins(accepted.reduce(0) { $0 + $1.skeins })) to Stash")
                        .bold()
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                }
            }
            .accessibilityIdentifier("commitBatch")
        }
    }

    // MARK: Actions

    private func load() async {
        do {
            let (fresh, freshItems) = try await auth.api.batch(id: batchID)
            batch = fresh
            items = freshItems.sorted { $0.seq < $1.seq }
            errorMessage = nil
        } catch is CancellationError {
        } catch {
            errorMessage = error.localizedDescription
            auth.handle(error)
        }
    }

    private func add(_ image: UIImage) async {
        guard let photo = LabelPhoto(image) else { return }
        uploading += 1
        defer { uploading -= 1 }
        do {
            try await auth.api.addBatchItem(photo, to: batchID, bin: batch?.defaultLocationId)
            await load()
        } catch {
            errorMessage = error.localizedDescription
            auth.handle(error)
        }
    }

    private func update(_ item: BatchItemDTO, _ change: BatchItemUpdate, reload: Bool = true) async {
        do {
            try await auth.api.updateBatchItem(item.id, in: batchID, change)
            if reload { await load() }
        } catch {
            errorMessage = error.localizedDescription
            auth.handle(error)
        }
    }

    private func commit() async {
        guard !isCommitting else { return }  // a second tap while the first is still going
        guard !accepted.isEmpty else {
            errorMessage = String(localized: "Accept at least one skein first: swipe right on it, or use Accept All Ready.")
            return
        }
        isCommitting = true
        defer { isCommitting = false }
        do {
            result = try await auth.api.commitBatch(id: batchID)
            await load()
            await StashStore().refresh(api: auth.api, context: context, auth: auth)
        } catch {
            errorMessage = error.localizedDescription
            auth.handle(error)
        }
    }
}

/// A skein in a batch: photo, what was read, and where it stands.
private struct BatchItemRow: View {
    let item: BatchItemDTO

    var body: some View {
        HStack(spacing: 12) {
            YarnPhoto(path: item.imageUrls.first, swatchHexes: [])
                .frame(width: 52, height: 52)
                .clipShape(.rect(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(item.status.isReading ? String(localized: "Reading the label…") : item.name.headline)
                    .font(.subheadline.weight(.semibold))
                if !item.name.subtitle.isEmpty {
                    Text(item.name.subtitle).font(.footnote).foregroundStyle(Color.primary.opacity(0.75))
                }
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(item.status == .failed ? AnyShapeStyle(Color.red) : AnyShapeStyle(Color.primary.opacity(0.75)))
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer()
            statusIcon
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private var detail: String {
        var parts = [Plural.skeins(item.skeins)]
        switch item.status {
        case .accepted: parts.append(String(localized: "Accepted"))
        case .committed: parts.append(String(localized: "Added to your stash"))
        case .failed: parts.append(item.error ?? String(localized: "Couldn't read it. Tap to fill in."))
        case .extracted:
            parts.append(item.hasUsableLabel ? String(localized: "Ready to check")
                                             : String(localized: "Couldn't read the name. Tap to fill in."))
        default: break
        }
        if let match = item.match, item.mergeIntoMatch {
            parts.append(String(localized: "Adds to your \(match.colorway ?? match.brand ?? String(localized: "existing yarn"))"))
        }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder private var statusIcon: some View {
        switch item.status {
        case .captured, .extracting: ProgressView()
        case .accepted: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityHidden(true)
        case .committed: Image(systemName: "basket.fill").foregroundStyle(Brand.accent).accessibilityHidden(true)
        case .failed: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).accessibilityHidden(true)
        default: Image(systemName: "chevron.right").foregroundStyle(Color.primary.opacity(0.4)).accessibilityHidden(true)
        }
    }
}

/// Check or fix one skein: the label fields, skeins, merging into yarn you already have, then Accept.
private struct BatchItemSheet: View {
    let batchID: String
    let item: BatchItemDTO
    let bins: [StorageLocationDTO]
    let onDone: () -> Void

    @Environment(AuthModel.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @State private var draft: LabelDraft
    @State private var merge: Bool
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(batchID: String, item: BatchItemDTO, bins: [StorageLocationDTO], onDone: @escaping () -> Void) {
        self.batchID = batchID
        self.item = item
        self.bins = bins
        self.onDone = onDone
        var d = item.label.map(LabelDraft.init) ?? LabelDraft()
        d.skeins = item.skeins
        d.locationID = item.locationId
        d.notes = item.notes ?? ""
        _draft = State(initialValue: d)
        _merge = State(initialValue: item.mergeIntoMatch)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let errorMessage { Section { ErrorRow(message: errorMessage) } }
                Section {
                    YarnPhoto(path: item.imageUrls.first, swatchHexes: [])
                        .aspectRatio(4 / 3, contentMode: .fit)
                        .clipShape(.rect(cornerRadius: 16))
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                if let match = item.match {
                    Section {
                        Toggle(isOn: $merge) {
                            Text("Add to the \(match.colorway ?? match.brand ?? "") you already have (\(Plural.skeins(match.skeins)))")
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    } footer: {
                        Text("Off: save it as a separate yarn.").footerStyle()
                    }
                }
                YarnFieldSections(draft: $draft, locations: bins)
                if item.status == .failed {
                    Section {
                        Button("Try Reading Again", systemImage: "arrow.clockwise") { Task { await save(status: nil, retry: true) } }
                    }
                }
            }
            .navigationTitle("Skein \(item.seq)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Button("Accept", systemImage: "checkmark") { Task { await save(status: "accepted") } }
                            .accessibilityIdentifier("acceptBatchItem")
                    }
                }
            }
        }
        .tint(Brand.accent)
    }

    private func save(status: String?, retry: Bool = false) async {
        if status == "accepted", let problem = draft.canSave ? nil : String(localized: "Add a brand, yarn name or colorway first.") {
            errorMessage = problem
            return
        }
        isSaving = true
        defer { isSaving = false }
        do {
            var change = BatchItemUpdate(label: draft.label, skeins: draft.skeins, status: status,
                                         locationId: draft.locationID, setsLocation: true, notes: draft.notes)
            if item.match != nil { change.mergeIntoMatch = merge }
            if retry { change = BatchItemUpdate(retry: true) }
            try await auth.api.updateBatchItem(item.id, in: batchID, change)
            onDone()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
            auth.handle(error)
        }
    }
}
