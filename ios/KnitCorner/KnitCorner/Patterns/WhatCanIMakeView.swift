import SwiftData
import SwiftUI

/// "What can I make?": choose a yarn weight and which of those yarns to combine, then see
/// patterns from your own library and from Ravelry that fit the yardage on hand.
struct WhatCanIMakeView: View {
    /// Open with this yarn's weight chosen (from a yarn's screen).
    var startingYarnID: String?

    @Environment(AuthModel.self) private var auth
    @Environment(\.modelContext) private var context
    /// False until the stash has been refreshed from the server this visit (the copy on the phone
    /// may be empty if Stash and Home haven't loaded yet).
    @State private var stashChecked = false
    @Query(sort: \StashYarn.totalYardage, order: .reverse) private var stash: [StashYarn]
    @State private var weight: YarnWeight?
    @State private var excluded: Set<String> = []
    @State private var craft = Craft.knitting
    @State private var type: PatternType?
    @State private var freeOnly = false
    @State private var library: [PatternDTO] = []
    @State private var ravelry: [SuggestionDTO]?
    @State private var ravelryEnabled = true
    @State private var ravelryError: String?
    /// A failed "Save to Patterns", shown above the results rather than instead of them.
    @State private var saveError: String?
    @State private var saved: Set<Int> = []
    @State private var saving: Set<Int> = []

    /// Weights that have yarn, thinnest first.
    private var weights: [YarnWeight] {
        YarnWeight.allCases.filter { w in stash.contains { $0.weight == w.rawValue } }
    }

    private var yarnsOfWeight: [StashYarn] {
        guard let weight else { return [] }
        return stash.filter { $0.weight == weight.rawValue }
    }

    private var chosen: [StashYarn] { yarnsOfWeight.filter { !excluded.contains($0.id) } }
    private var yardsOnHand: Int { chosen.reduce(0) { $0 + $1.totalYardage } }

    /// Everything the Ravelry search depends on; a change reloads it.
    private var searchKey: String {
        [weight?.rawValue ?? "", chosen.map(\.id).sorted().joined(separator: ","), craft.rawValue,
         type?.rawValue ?? "", freeOnly ? "1" : "0"].joined(separator: "|")
    }

    var body: some View {
        List {
            if weights.isEmpty && !stashChecked {
                HStack { ProgressView(); Text("Loading your stash…") }
            } else if weights.isEmpty {
                ContentUnavailableView("No Yarn Yet", systemImage: "basket",
                                       description: Text("Add yarn with a weight to your stash, then come back."))
            } else {
                weightSection
                yarnSection
                filterSection
                librarySection
                ravelrySection
            }
        }
        .navigationTitle("What Can I Make?")
        .navigationBarTitleDisplayMode(.inline)
        .task { await loadLibrary() }
        .task {
            await StashStore().refresh(api: auth.api, context: context, auth: auth)
            stashChecked = true
            if weight == nil { weight = weights.first }
        }
        .task(id: searchKey) { await loadRavelry() }
        .onAppear {
            if weight == nil {
                let start = startingYarnID.flatMap { id in stash.first { $0.id == id } }
                weight = start.flatMap { YarnWeight(rawValue: $0.weight) } ?? weights.first
            }
        }
    }

    // MARK: Sections

    private var weightSection: some View {
        Section {
            WeightChips(selection: Binding(get: { weight }, set: { new in
                if let new { weight = new; excluded = [] }
            }), options: weights, showsAll: false)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
        } header: {
            SectionHeader("Yarn Weight")
        }
    }

    private var yarnSection: some View {
        Section {
            ForEach(yarnsOfWeight) { yarn in
                Button {
                    if excluded.contains(yarn.id) { excluded.remove(yarn.id) } else { excluded.insert(yarn.id) }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: excluded.contains(yarn.id) ? "circle" : "checkmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(excluded.contains(yarn.id) ? AnyShapeStyle(Color.primary.opacity(0.5)) : AnyShapeStyle(.tint))
                            .accessibilityHidden(true)
                        YarnPhoto(path: yarn.imagePath, swatchHexes: yarn.swatchHexes)
                            .frame(width: 36, height: 36)
                            .clipShape(.rect(cornerRadius: 8))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(yarn.name.headline).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                            Text([yarn.name.subtitle, Yardage.text(yarn.totalYardage)].filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.footnote)
                                .foregroundStyle(Color.primary.opacity(0.75))
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(excluded.contains(yarn.id) ? .isButton : [.isButton, .isSelected])
            }
        } header: {
            HStack(alignment: .firstTextBaseline) {
                SectionHeader("Combine")
                Spacer()
                Text(Yardage.text(yardsOnHand))
                    .font(.subheadline.monospacedDigit().weight(.semibold))
                    .foregroundStyle(Color.primary.opacity(0.75))
            }
        } footer: {
            Text("Untick yarn you don't want to use. Patterns are matched to the combined yardage.").footerStyle()
        }
    }

    private var filterSection: some View {
        Section {
            Picker("Craft", selection: $craft) {
                ForEach(Craft.allCases) { Text($0.label).tag($0) }
            }
            Picker("Type", selection: $type) {
                Text("Anything").tag(PatternType?.none)
                ForEach(PatternType.allCases) { Text($0.label).tag(Optional($0)) }
            }
            Toggle("Free patterns only", isOn: $freeOnly)
        } header: {
            SectionHeader("Ideas From Ravelry")
        }
    }

    @ViewBuilder private var librarySection: some View {
        if let weight {
            let matches = MakeMatch.library(library, weight: weight, yardsOnHand: yardsOnHand)
            Section {
                if matches.isEmpty {
                    Text("None of your patterns fit this yarn yet.")
                        .foregroundStyle(Color.primary.opacity(0.75))
                }
                ForEach(matches) { pattern in
                    NavigationLink {
                        PatternDetailView(patternID: pattern.id, store: PatternStore())
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(pattern.name).font(.body.weight(.medium))
                            Text([pattern.designer ?? "", pattern.requiredYardage.map(Yardage.text) ?? ""]
                                .filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.footnote)
                                .foregroundStyle(Color.primary.opacity(0.75))
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
            } header: {
                SectionHeader("From Your Patterns")
            }
        }
    }

    @ViewBuilder private var ravelrySection: some View {
        if ravelryEnabled {
            Section {
                if let saveError {
                    ErrorRow(message: saveError)
                }
                if let ravelryError {
                    ErrorRow(message: ravelryError)
                } else if let ravelry {
                    if ravelry.isEmpty {
                        Text("No matches. Try another type, or turn off Free only.")
                            .foregroundStyle(Color.primary.opacity(0.75))
                    }
                    ForEach(ravelry) { suggestion in
                        SuggestionRow(suggestion: suggestion,
                                      isSaved: saved.contains(suggestion.id),
                                      isSaving: saving.contains(suggestion.id)) {
                            Task { await save(suggestion) }
                        }
                    }
                } else {
                    HStack { ProgressView(); Text("Asking Ravelry…") }
                }
            } header: {
                SectionHeader("From Ravelry")
            } footer: {
                Text("Pattern details and photos from Ravelry.").footerStyle()
            }
        }
    }

    // MARK: Loading

    private func loadLibrary() async {
        library = (try? await auth.api.patterns()) ?? []
    }

    private func loadRavelry() async {
        guard !chosen.isEmpty else { ravelry = []; return }
        ravelry = nil
        ravelryError = nil
        // Let quick taps on the checkboxes settle into one search.
        try? await Task.sleep(for: .milliseconds(400))
        guard !Task.isCancelled else { return }
        do {
            let response = try await auth.api.suggestions(yarnIDs: chosen.map(\.id), craft: craft,
                                                          type: type, freeOnly: freeOnly)
            guard !Task.isCancelled else { return }
            ravelryEnabled = response.enabled
            ravelry = response.suggestions
            ravelryError = nil
        } catch is CancellationError {
        } catch {
            // A search that was replaced by a newer one mustn't leave its error behind.
            guard !Task.isCancelled else { return }
            ravelryError = error.localizedDescription
            auth.handle(error)
        }
    }

    private func save(_ suggestion: SuggestionDTO) async {
        saving.insert(suggestion.id)
        defer { saving.remove(suggestion.id) }
        do {
            _ = try await auth.api.createPattern(suggestion.asPatternFields, pdf: nil, cover: nil)
            saved.insert(suggestion.id)
            saveError = nil
            await loadLibrary()
        } catch {
            saveError = error.localizedDescription
            auth.handle(error)
        }
    }
}

/// A Ravelry pattern: photo, name, designer, yardage and price, with Open and Save.
private struct SuggestionRow: View {
    let suggestion: SuggestionDTO
    let isSaved: Bool
    let isSaving: Bool
    let onSave: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            AsyncImage(url: suggestion.photoURL) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Color.primary.opacity(0.08)
            }
            .frame(width: 64, height: 64)
            .clipShape(.rect(cornerRadius: 10))
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(suggestion.name).font(.subheadline.weight(.semibold))
                Text([suggestion.designer ?? "", suggestion.yardageText ?? "", suggestion.priceText]
                    .filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.footnote)
                    .foregroundStyle(Color.primary.opacity(0.75))
                if suggestion.match == "yarn" {
                    Text("Made with this exact yarn")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.tint)
                }
                HStack(spacing: 16) {
                    if let link = suggestion.link {
                        Link("Open on Ravelry", destination: link)
                    }
                    if isSaving {
                        ProgressView()
                    } else if isSaved {
                        Label("Saved", systemImage: "checkmark").foregroundStyle(Color.primary.opacity(0.75))
                    } else {
                        Button("Save to Patterns", action: onSave)
                    }
                }
                .font(.footnote.weight(.medium))
                .buttonStyle(.borderless)
                .padding(.top, 2)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 4)
    }
}
