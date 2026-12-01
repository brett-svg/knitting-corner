import SwiftUI

/// The Tools tab: needles, hooks and notions, plus storage bins and their printable labels.
struct ToolsView: View {
    @Environment(AuthModel.self) private var auth
    @State private var store = ToolStore()
    /// Grows with the text size, so large icons don't overlap their labels.
    @ScaledMetric(relativeTo: .body) private var iconWidth = 28.0

    var body: some View {
        NavigationStack {
            List {
                if let message = store.errorMessage {
                    Section { ErrorRow(message: message) }
                }
                Section {
                    NavigationLink { NeedlesView(store: store) } label: {
                        row("Needles", systemImage: "line.diagonal", count: store.needles.reduce(0) { $0 + $1.quantity })
                    }
                    NavigationLink { HooksView(store: store) } label: {
                        row("Hooks", systemImage: "scribble", count: store.hooks.reduce(0) { $0 + $1.quantity })
                    }
                    NavigationLink { NotionsView(store: store) } label: {
                        row("Notions", systemImage: "scissors", count: store.notions.count)
                    }
                } header: {
                    SectionHeader("Knitting & Crochet")
                }
                Section {
                    NavigationLink { BinsView(store: store) } label: {
                        row("Bins", systemImage: "shippingbox", count: store.bins.count)
                    }
                    NavigationLink { BinLabelsView(store: store) } label: {
                        HStack(spacing: 12) {
                            icon("printer")
                            Text("Bin Labels")
                        }
                    }
                } header: {
                    SectionHeader("Storage")
                } footer: {
                    Text("Bins are where your yarn lives. Print a label for each one listing what's inside.").footerStyle()
                }
            }
            .navigationTitle("Tools")
            .toolbar { AccountToolbarItem() }
            .refreshable { await store.refresh(auth: auth) }
            .task { await store.refresh(auth: auth) }
        }
    }

    private func row(_ title: LocalizedStringKey, systemImage: String, count: Int) -> some View {
        HStack(spacing: 12) {
            icon(systemImage)
            Text(title)
            Spacer()
            if store.hasLoaded {
                Text(count, format: .number)
                    .monospacedDigit()
                    .foregroundStyle(Color.primary.opacity(0.75))
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func icon(_ systemImage: String) -> some View {
        Image(systemName: systemImage)
            .foregroundStyle(.tint)
            .frame(width: iconWidth)
            .accessibilityHidden(true)
    }
}

#Preview {
    ToolsView().environment(AuthModel(tokens: InMemoryTokenStore()))
}
