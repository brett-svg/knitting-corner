import SwiftUI

/// The Patterns tab: your pattern library as a grid of covers.
struct PatternsView: View {
    @Environment(AuthModel.self) private var auth
    @State private var store = PatternStore()
    @State private var search = ""
    @State private var path: [String] = []
    @State private var isAdding = false
    @State private var weight: YarnWeight?

    private var visible: [PatternDTO] {
        PatternStore.filter(store.patterns, search: search).filter { weight == nil || $0.weight == weight }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    WeightChips(selection: $weight)
                    if let message = store.errorMessage {
                        ErrorRow(message: message).padding(.horizontal)
                    } else if store.isOffline {
                        OfflineNote().padding(.horizontal)
                    }
                    // Top-aligned: cards whose text wraps are taller, and centering would stagger the covers.
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 16, alignment: .top)], spacing: 20) {
                        ForEach(visible) { pattern in
                            NavigationLink(value: pattern.id) {
                                PatternCard(pattern: pattern)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal)
                }
                .padding(.bottom, 24)
            }
            .overlay { emptyState }
            .navigationTitle("Patterns")
            // Always shown, as on Stash; letting it hide on scroll left it stuck half-collapsed.
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Search patterns")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink {
                        WhatCanIMakeView()
                    } label: {
                        Label("What Can I Make?", systemImage: "sparkles")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Add Pattern", systemImage: "plus") { isAdding = true }
                        .buttonStyle(.glassProminent)
                }
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
                AccountToolbarItem()
            }
            .refreshable { await store.refresh(auth: auth) }
            .task { await store.refresh(auth: auth) }
            .navigationDestination(for: String.self) { id in
                PatternDetailView(patternID: id, store: store)
            }
            .sheet(isPresented: $isAdding) {
                PatternEditSheet(mode: .create) { id in
                    Task {
                        await store.refresh(auth: auth)
                        path.append(id)
                    }
                }
            }
        }
    }

    @ViewBuilder private var emptyState: some View {
        if !store.hasLoaded {
            ProgressView()
        } else if visible.isEmpty && store.errorMessage == nil {
            if search.isEmpty && weight == nil {
                ContentUnavailableView {
                    Label("No Patterns Yet", systemImage: "book.pages")
                } description: {
                    Text("Add a pattern PDF and \(Brand.appName) fills in the details for you.")
                } actions: {
                    Button("Add Pattern") { isAdding = true }
                        .buttonStyle(.borderedProminent)
                }
            } else if search.isEmpty, let weight {
                ContentUnavailableView("No \(weight.rawValue) Patterns", systemImage: "line.3.horizontal.decrease",
                                       description: Text("Tap All to see every pattern."))
            } else {
                ContentUnavailableView.search(text: search)
            }
        }
    }
}

/// One pattern in the grid: cover, name, designer and weight.
struct PatternCard: View {
    let pattern: PatternDTO

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            YarnPhoto(path: pattern.coverUrl, swatchHexes: pattern.coverHexes)
                .aspectRatio(3 / 4, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 16))
                .overlay(alignment: .bottomTrailing) {
                    if pattern.hasPDF {
                        Image(systemName: "doc.richtext")
                            .font(.caption)
                            .padding(6)
                            .background(.regularMaterial, in: .circle)
                            .padding(8)
                    }
                }
            VStack(alignment: .leading, spacing: 2) {
                Text(pattern.name)
                    .font(.subheadline.weight(.semibold))
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(Color.primary.opacity(0.75))
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([pattern.name, subtitle, pattern.hasPDF ? String(localized: "PDF") : ""]
            .filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
    }

    private var subtitle: String {
        [pattern.designer ?? "", pattern.yarnWeight ?? "", pattern.requiredYardage.map(Yardage.text) ?? ""]
            .filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

#Preview {
    PatternsView().environment(AuthModel(tokens: InMemoryTokenStore()))
}
