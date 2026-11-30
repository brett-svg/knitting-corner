import SwiftUI

/// "Add Yarn": photograph the label, let the phone read it, review, save.
struct AddYarnSheet: View {
    let locations: [StorageLocationDTO]
    let onSaved: () -> Void

    @Environment(AuthModel.self) private var auth
    @Environment(\.labelReader) private var reader
    @Environment(\.dismiss) private var dismiss
    @Environment(\.usesSampleLabelPhoto) private var usesSamplePhoto
    @State private var scanner = LabelScanner()

    init(locations: [StorageLocationDTO], scanner: LabelScanner = LabelScanner(), onSaved: @escaping () -> Void) {
        self.locations = locations
        self.onSaved = onSaved
        _scanner = State(initialValue: scanner)
    }

    var body: some View {
        NavigationStack {
            Group {
                switch scanner.phase {
                case .capturing:
                    capture
                case .reading(let message):
                    reading(message)
                case .reviewing, .saving:
                    LabelReviewForm(scanner: scanner, locations: locations)
                case .saved(let skeins, let merged):
                    saved(skeins: skeins, merged: merged)
                }
            }
            .navigationTitle("Add Yarn")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isSaved ? "Done" : "Cancel", systemImage: isSaved ? "checkmark" : "xmark") {
                        dismiss()
                    }
                }
            }
        }
        .tint(Brand.accent)
        .interactiveDismissDisabled(scanner.phase != .capturing && !isSaved)
        .onAppear {
            #if DEBUG
            // Drawn here, not at launch: rendering SwiftUI before the window exists resets the app's accent color.
            if usesSamplePhoto, scanner.front == nil { scanner.front = UITestSupport.sampleLabelPhoto() }
            #endif
        }
        .sensoryFeedback(.success, trigger: isSaved) { _, new in new }
    }

    private var isSaved: Bool {
        if case .saved = scanner.phase { true } else { false }
    }

    // MARK: Capture

    private var capture: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                PhotoSlot(title: "Front of the label",
                          hint: "Brand, yarn name and colorway. Fill the frame with the label.",
                          photo: $scanner.front)
                PhotoSlot(title: "Back (optional)",
                          hint: "Yardage, fiber and dye lot are often on the back.",
                          photo: $scanner.back)
                Text("Your iPhone reads the label itself. If it can't, the photos go to \(Brand.appName)'s server, which uses Anthropic's Claude AI to read them.")
                    .font(.footnote)
                    .foregroundStyle(Color.primary.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding()
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 12) {
                Button {
                    Task { await scanner.read(api: auth.api, reader: reader) }
                } label: {
                    Label("Read Label", systemImage: "sparkles")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .disabled(scanner.front == nil)
                .accessibilityIdentifier("readLabel")

                Button("Enter Details Manually") { scanner.enterManually() }
                    .controlSize(.large)
            }
            .padding()
        }
    }

    // MARK: Reading

    private func reading(_ message: String) -> some View {
        VStack(spacing: 20) {
            if let front = scanner.front {
                Image(uiImage: front.image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 200, height: 200)
                    .clipShape(.rect(cornerRadius: 20))
                    .accessibilityHidden(true)
            }
            ProgressView()
            Text(message)
                .font(.headline)
                .multilineTextAlignment(.center)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }

    // MARK: Saved

    private func saved(skeins: Int, merged: Bool) -> some View {
        ContentUnavailableView {
            Label {
                Text(merged ? "Added to Existing Yarn" : "Added to Your Stash")
            } icon: {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.tint)
            }
        } description: {
            Text(Plural.skeins(skeins) + " " + String(localized: "saved."))
        } actions: {
            Button("Add Another") { scanner.startOver() }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            Button("Done") { dismiss() }
                .controlSize(.large)
        }
        .onAppear(perform: onSaved)
    }
}
