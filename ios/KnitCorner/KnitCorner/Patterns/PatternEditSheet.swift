import PDFKit
import SwiftUI
import UniformTypeIdentifiers

/// Add Pattern (optionally from a PDF, which fills in the details) or edit one.
struct PatternEditSheet: View {
    enum Mode {
        case create
        case edit(PatternDTO)
    }

    let mode: Mode
    /// Called with the pattern's id after a successful save.
    let onSaved: (String) -> Void

    @Environment(AuthModel.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @State private var fields: PatternFields
    @State private var pdf: ChosenPDF?
    @State private var isChoosingPDF = false
    @State private var isReading = false
    @State private var readNote: String?
    /// What the current PDF filled in, so choosing another PDF can take it back.
    @State private var lastFill: (before: PatternFields, after: PatternFields)?
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var isConfirmingDiscard = false
    private let original: PatternFields

    init(mode: Mode, onSaved: @escaping (String) -> Void = { _ in }) {
        self.mode = mode
        self.onSaved = onSaved
        let start = switch mode {
        case .create: PatternFields()
        case .edit(let pattern): PatternFields(pattern)
        }
        original = start
        _fields = State(initialValue: start)
    }

    private var isNew: Bool { if case .create = mode { true } else { false } }
    private var hasChanges: Bool {
        isNew ? (fields != original || pdf != nil) : !fields.patch(from: original).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                if let errorMessage {
                    Section { ErrorRow(message: errorMessage) }
                }
                if isNew { pdfSection }
                Section {
                    TextField("Name", text: $fields.name, axis: .vertical)
                        .accessibilityIdentifier("patternName")
                    TextField("Designer", text: $fields.designer, axis: .vertical)
                    TextField("Link (https://…)", text: $fields.externalURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    SectionHeader("Pattern")
                }
                Section {
                    Picker("Yarn weight", selection: $fields.weight) {
                        Text("Unknown").tag(YarnWeight?.none)
                        ForEach(YarnWeight.allCases) { Text($0.rawValue).tag(Optional($0)) }
                    }
                    LabeledContent("Yardage needed") {
                        TextField("Yards", text: $fields.requiredYardage)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .accessibilityLabel("Yardage needed")
                    }
                    field("Needle size", $fields.needleSize)
                    field("Gauge", $fields.gauge)
                    field("Sizes", $fields.sizes)
                    field("Garment type", $fields.garmentType)
                    field("Construction", $fields.construction)
                    field("Techniques", $fields.techniques)
                    field("Recommended yarn", $fields.recommendedYarn)
                } header: {
                    SectionHeader("Details")
                }
                Section {
                    TextField("Notes", text: $fields.notes, axis: .vertical)
                        .lineLimit(3...10)
                } header: {
                    SectionHeader("Notes")
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(isNew ? "Add Pattern" : "Edit Pattern")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") {
                        if hasChanges { isConfirmingDiscard = true } else { dismiss() }
                    }
                    .confirmationDialog("Discard this pattern?", isPresented: $isConfirmingDiscard) {
                        Button("Discard", role: .destructive) { dismiss() }
                        Button("Keep Editing", role: .cancel) {}
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Button(isNew ? "Add" : "Save", systemImage: "checkmark") {
                            Task { await save() }
                        }
                        .accessibilityIdentifier("savePattern")
                    }
                }
            }
            .fileImporter(isPresented: $isChoosingPDF, allowedContentTypes: [.pdf]) { result in
                Task { await choose(result) }
            }
        }
        .tint(Brand.accent)
        .interactiveDismissDisabled(hasChanges || isSaving)
    }

    private func field(_ title: LocalizedStringKey, _ text: Binding<String>) -> some View {
        LabeledContent {
            TextField(title, text: text, axis: .vertical)
                .lineLimit(1...4)
                .multilineTextAlignment(.trailing)
                .accessibilityLabel(Text(title))
        } label: {
            Text(title)
        }
    }

    // MARK: PDF

    private var pdfSection: some View {
        Section {
            if let pdf {
                HStack(spacing: 14) {
                    if let cover = pdf.coverImage {
                        Image(uiImage: cover)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 60, height: 80)
                            .clipShape(.rect(cornerRadius: 8))
                            .accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: pdf.filename)
                            .font(.subheadline.weight(.semibold))
                        if isReading {
                            HStack(spacing: 6) {
                                ProgressView()
                                Text("Reading the pattern…")
                            }
                            .font(.footnote)
                        } else if let readNote {
                            Text(readNote)
                                .font(.footnote)
                                .foregroundStyle(Color.primary.opacity(0.75))
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                Button("Choose a Different PDF") { isChoosingPDF = true }
            } else {
                Button("Choose a PDF", systemImage: "doc.badge.plus") { isChoosingPDF = true }
                    .accessibilityIdentifier("choosePDF")
            }
        } header: {
            SectionHeader("PDF")
        } footer: {
            if pdf == nil {
                Text("Optional. \(Brand.appName) keeps it with the pattern and reads the name, yarn and gauge from it. To read it, the PDF goes to \(Brand.appName)'s server, which uses Anthropic's Claude AI.").footerStyle()
            }
        }
    }

    private func choose(_ result: Result<URL, Error>) async {
        errorMessage = nil
        do {
            let url = try result.get()
            // Files from the document picker are outside the app's sandbox; ask for access first.
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            guard data.count <= 25 * 1024 * 1024 else {
                errorMessage = String(localized: "That PDF is over 25 MB, the most \(Brand.appName) can store.")
                return
            }
            guard let chosen = ChosenPDF(data: data, filename: url.lastPathComponent) else {
                errorMessage = String(localized: "That file couldn't be opened as a PDF.")
                return
            }
            if let lastFill { fields.undoFill(before: lastFill.before, after: lastFill.after) }
            lastFill = nil
            readNote = nil
            pdf = chosen
            await read(chosen)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func read(_ chosen: ChosenPDF) async {
        isReading = true
        // A newer PDF may be chosen while this one is being read; only the current one counts.
        defer { if pdf == chosen { isReading = false } }
        do {
            let extracted = try await auth.api.extractPattern(pdf: chosen.data, filename: chosen.filename)
            guard pdf == chosen else { return }
            let before = fields
            fields.fillBlanks(from: extracted)
            lastFill = (before, fields)
            readNote = String(localized: "Details filled in from the PDF. Check them below.")
        } catch {
            guard pdf == chosen else { return }
            // Reading is a convenience; the pattern can still be saved by hand.
            readNote = String(localized: "Couldn't read the details. Fill them in below.")
            auth.handle(error)
        }
    }

    // MARK: Save

    private func save() async {
        if let problem = fields.problem(since: isNew ? nil : original) {
            errorMessage = problem
            return
        }
        isSaving = true
        defer { isSaving = false }
        do {
            switch mode {
            case .create:
                let id = try await auth.api.createPattern(fields, pdf: pdf?.data, cover: pdf?.coverJPEG)
                if let data = pdf?.data { _ = try? PatternPDFCache.store(data, patternID: id) }
                onSaved(id)
            case .edit(let pattern):
                let patch = fields.patch(from: original)
                if !patch.isEmpty { try await auth.api.updatePattern(id: pattern.id, patch) }
                onSaved(pattern.id)
            }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
            auth.handle(error)
        }
    }
}

/// A PDF picked from Files, with its first page drawn as the cover.
struct ChosenPDF: Equatable {
    let data: Data
    let filename: String
    let coverImage: UIImage?

    init?(data: Data, filename: String) {
        guard let document = PDFDocument(data: data), document.pageCount > 0 else { return nil }
        self.data = data
        self.filename = filename
        coverImage = document.page(at: 0)?.thumbnail(of: CGSize(width: 600, height: 800), for: .mediaBox)
    }

    var coverJPEG: Data? { coverImage?.jpegData(compressionQuality: 0.8) }

    static func == (a: ChosenPDF, b: ChosenPDF) -> Bool { a.data == b.data }
}
