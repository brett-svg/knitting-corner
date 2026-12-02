import SwiftUI

/// Edit what was read before saving. Fields the phone couldn't confirm against the label's
/// text get a "Check" marker; fields filled from Ravelry get a Ravelry marker.
struct LabelReviewForm: View {
    @Bindable var scanner: LabelScanner
    let locations: [StorageLocationDTO]

    @Environment(AuthModel.self) private var auth
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // ScrollViewReader lets the form jump to the duplicate prompt: it appears at the top,
        // but Save is at the bottom, so without the jump nothing would seem to happen.
        ScrollViewReader { proxy in
        Form {
            header

            if let duplicate = scanner.duplicate {
                duplicateSection(duplicate)
                    .id("duplicate")
            }

            YarnFieldSections(draft: $scanner.draft, locations: locations,
                              unconfirmed: scanner.unconfirmed, fromRavelry: scanner.fromRavelry)

            if let message = scanner.errorMessage {
                Section { ErrorRow(message: message) }
            }

            Section {
                Button {
                    Task { await scanner.save(api: auth.api) }
                } label: {
                    HStack {
                        Spacer()
                        if scanner.phase == .saving { ProgressView().padding(.trailing, 4) }
                        Text("Save to Stash").bold()
                        Spacer()
                    }
                }
                .disabled(scanner.phase == .saving || scanner.duplicate != nil)
                .accessibilityIdentifier("saveYarn")
            }
        }
        // Any scroll closes the keyboard, so it never sits over the Save button.
        .scrollDismissesKeyboard(.immediately)
        .onChange(of: scanner.duplicate != nil) { _, shown in
            if shown { withAnimation { proxy.scrollTo("duplicate", anchor: .top) } }
        }
        }
    }

    // MARK: Header

    private var header: some View {
        // At accessibility text sizes, stack the thumbnail above the text so the text gets the full width.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 14))
        return Section {
            layout {
                if let front = scanner.front {
                    Image(uiImage: front.image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 72, height: 72)
                        .clipShape(.rect(cornerRadius: 12))
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(sourceText).font(.subheadline.weight(.semibold))
                    if let match = scanner.ravelryMatch {
                        Text("Matched on Ravelry: \(match.company) \(match.name)")
                            .font(.footnote)
                            .foregroundStyle(Color.primary.opacity(0.75))
                    }
                    if !scanner.unconfirmed.isEmpty {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Image(systemName: "questionmark.circle.fill")
                                .foregroundStyle(.orange)
                                .accessibilityHidden(true)
                            Text("Check the marked fields.")
                        }
                        .font(.footnote)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private var sourceText: String {
        switch scanner.source {
        case .onDevice: String(localized: "Read on your iPhone")
        case .claude: String(localized: "Read by \(Brand.appName)'s server")
        case .manual, nil: String(localized: "Enter the details")
        }
    }

    // MARK: Duplicate

    private func duplicateSection(_ duplicate: DuplicateYarn) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 4) {
                Text("You already have \(Plural.skeins(duplicate.skeins)) of this yarn.")
                    .font(.headline)
                Text([duplicate.brand, duplicate.colorway, duplicate.dyeLot.map { String(localized: "lot \($0)") }]
                    .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(Color.primary.opacity(0.75))
            }
            .fixedSize(horizontal: false, vertical: true)
            Button("Add \(Plural.skeins(scanner.draft.skeins)) to it (\(duplicate.skeins + scanner.draft.skeins) total)") {
                Task { await scanner.addToDuplicate(api: auth.api) }
            }
            .accessibilityIdentifier("addToExisting")
            Button("Save as a Separate Yarn") {
                Task {
                    scanner.dismissDuplicate()
                    await scanner.save(api: auth.api, force: true)
                }
            }
        }
    }
}
