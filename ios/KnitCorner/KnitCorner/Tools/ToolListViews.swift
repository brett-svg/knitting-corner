import SwiftUI

/// Needles: size, type, length and material, with how many of each.
struct NeedlesView: View {
    let store: ToolStore
    @Environment(AuthModel.self) private var auth
    @State private var isAdding = false
    @State private var errorMessage: String?

    var body: some View {
        ToolList(title: "Needles", isEmpty: store.needles.isEmpty, emptyText: "Add the needles you own so you know what you have before you buy more.",
                 errorMessage: errorMessage, onAdd: { isAdding = true }) {
            ForEach(store.needles) { needle in
                QuantityRow(title: needle.sizeText, detail: needle.detailText, quantity: needle.quantity) { quantity in
                    await change { try await auth.api.setQuantity(quantity, of: .needle, id: needle.id) }
                }
                .swipeActions {
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        Task { await change { try await auth.api.deleteTool(.needle, id: needle.id) } }
                    }
                }
            }
        }
        .sheet(isPresented: $isAdding) {
            AddToolSheet(kind: .needle) { tool in await change { try await auth.api.addTool(tool) } }
        }
    }

    private func change(_ work: () async throws -> Void) async {
        errorMessage = await store.perform(auth: auth, work)
    }
}

/// Crochet hooks.
struct HooksView: View {
    let store: ToolStore
    @Environment(AuthModel.self) private var auth
    @State private var isAdding = false
    @State private var errorMessage: String?

    var body: some View {
        ToolList(title: "Hooks", isEmpty: store.hooks.isEmpty, emptyText: "Add your crochet hooks.",
                 errorMessage: errorMessage, onAdd: { isAdding = true }) {
            ForEach(store.hooks) { hook in
                QuantityRow(title: hook.sizeText, detail: hook.material ?? "", quantity: hook.quantity) { quantity in
                    await change { try await auth.api.setQuantity(quantity, of: .hook, id: hook.id) }
                }
                .swipeActions {
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        Task { await change { try await auth.api.deleteTool(.hook, id: hook.id) } }
                    }
                }
            }
        }
        .sheet(isPresented: $isAdding) {
            AddToolSheet(kind: .hook) { tool in await change { try await auth.api.addTool(tool) } }
        }
    }

    private func change(_ work: () async throws -> Void) async {
        errorMessage = await store.perform(auth: auth, work)
    }
}

/// Stitch markers, tapestry needles, cable needles…
struct NotionsView: View {
    let store: ToolStore
    @Environment(AuthModel.self) private var auth
    @State private var isAdding = false
    @State private var errorMessage: String?

    var body: some View {
        ToolList(title: "Notions", isEmpty: store.notions.isEmpty, emptyText: "Stitch markers, tapestry needles, cable needles and the like.",
                 errorMessage: errorMessage, onAdd: { isAdding = true }) {
            ForEach(store.notions) { notion in
                QuantityRow(title: notion.name, detail: "", quantity: notion.quantity) { quantity in
                    await change { try await auth.api.setQuantity(quantity, of: .notion, id: notion.id) }
                }
                .swipeActions {
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        Task { await change { try await auth.api.deleteTool(.notion, id: notion.id) } }
                    }
                }
            }
        }
        .sheet(isPresented: $isAdding) {
            AddToolSheet(kind: .notion) { tool in await change { try await auth.api.addTool(tool) } }
        }
    }

    private func change(_ work: () async throws -> Void) async {
        errorMessage = await store.perform(auth: auth, work)
    }
}

/// The shared frame of the three tool lists: error, rows, empty state and an Add button.
private struct ToolList<Rows: View>: View {
    let title: LocalizedStringKey
    let isEmpty: Bool
    let emptyText: LocalizedStringKey
    let errorMessage: String?
    let onAdd: () -> Void
    @ViewBuilder let rows: Rows

    var body: some View {
        List {
            if let errorMessage {
                Section { ErrorRow(message: errorMessage) }
            }
            Section {
                rows
            } footer: {
                if !isEmpty { Text("Swipe left on one to delete it.").footerStyle() }
            }
        }
        .overlay {
            if isEmpty {
                ContentUnavailableView {
                    Label {
                        Text("None Yet")
                    } icon: {
                        Image(systemName: "tray")
                    }
                } description: {
                    Text(emptyText)
                } actions: {
                    Button("Add", action: onAdd).buttonStyle(.borderedProminent)
                }
            }
        }
        .navigationTitle(title)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Add", systemImage: "plus", action: onAdd)
            }
        }
    }
}

/// A tool with a stepper for how many you have. Saves each change.
private struct QuantityRow: View {
    let title: String
    let detail: String
    let quantity: Int
    let onChange: (Int) async -> Void

    @State private var isSaving = false

    var body: some View {
        Stepper {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title).font(.body.weight(.medium))
                if !detail.isEmpty {
                    Text(verbatim: detail)
                        .font(.footnote)
                        .foregroundStyle(Color.primary.opacity(0.75))
                }
                Text("Quantity: \(quantity)")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(Color.primary.opacity(0.75))
            }
            .fixedSize(horizontal: false, vertical: true)
        } onIncrement: {
            update(quantity + 1)
        } onDecrement: {
            if quantity > 1 { update(quantity - 1) }
        }
        .disabled(isSaving)
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text("\(quantity)"))
    }

    private func update(_ value: Int) {
        isSaving = true
        Task {
            await onChange(value)
            isSaving = false
        }
    }
}
