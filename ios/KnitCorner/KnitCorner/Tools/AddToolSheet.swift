import SwiftUI

/// Add a needle (size, type, length, material), hook (size, material) or notion (name).
struct AddToolSheet: View {
    let kind: ToolKind
    let onAdd: (NewTool) async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var size: ToolSize.Size?
    @State private var type = NeedleType.circular
    @State private var length = ""
    @State private var material = ""
    @State private var name = ""
    @State private var quantity = 1
    @State private var problem: String?
    @State private var isSaving = false

    private var title: LocalizedStringKey {
        switch kind {
        case .needle: "Add Needle"
        case .hook: "Add Hook"
        case .notion: "Add Notion"
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                if let problem {
                    Section { ErrorRow(message: problem) }
                }
                Section {
                    switch kind {
                    case .needle, .hook:
                        Picker("Size", selection: $size) {
                            Text("Choose…").tag(ToolSize.Size?.none)
                            ForEach(kind == .needle ? ToolSize.needles : ToolSize.hooks) {
                                Text(verbatim: $0.label).tag(Optional($0))
                            }
                        }
                        if kind == .needle {
                            Picker("Type", selection: $type) {
                                ForEach(NeedleType.allCases) { Text(verbatim: $0.label).tag($0) }
                            }
                            if type == .circular || type == .dpn || type == .straight {
                                LabeledContent("Length (cm)") {
                                    TextField("e.g. 80", text: $length)
                                        .keyboardType(.numberPad)
                                        .multilineTextAlignment(.trailing)
                                        .accessibilityLabel("Length in centimeters")
                                }
                            }
                        }
                        TextField("Material (wood, metal…)", text: $material)
                    case .notion:
                        TextField("Name", text: $name)
                            .textInputAutocapitalization(.sentences)
                    }
                    Stepper(value: $quantity, in: 1...999) {
                        ValueRow(title: "Quantity") { Text(quantity, format: .number) }
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Button("Add", systemImage: "checkmark") { Task { await save() } }
                            .accessibilityIdentifier("saveTool")
                    }
                }
            }
        }
        .tint(Brand.accent)
        .presentationDetents([.medium, .large])
    }

    private func save() async {
        var tool = NewTool(kind: kind, quantity: quantity)
        let trimmedMaterial = material.trimmingCharacters(in: .whitespaces)
        switch kind {
        case .needle, .hook:
            guard let size else {
                problem = String(localized: "Choose a size.")
                return
            }
            tool.sizeMm = size.mm
            tool.sizeUs = size.us
            tool.material = trimmedMaterial.isEmpty ? nil : trimmedMaterial
            if kind == .needle {
                tool.type = type.rawValue
                tool.lengthCm = Int(length.filter(\.isNumber))
            }
        case .notion:
            let trimmed = name.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else {
                problem = String(localized: "Give it a name.")
                return
            }
            tool.name = trimmed
        }
        isSaving = true
        await onAdd(tool)
        isSaving = false
        dismiss()
    }
}
