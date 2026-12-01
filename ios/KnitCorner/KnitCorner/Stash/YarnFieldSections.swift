import SwiftUI

/// The yarn's fields as `Form` sections: label, per skein, and where it lives in the stash.
/// Shared by Add Yarn's review step and Edit Yarn.
///
/// `unconfirmed` fields get a "Check this" marker (the phone may have misread them);
/// `fromRavelry` fields get a Ravelry marker.
struct YarnFieldSections: View {
    @Binding var draft: LabelDraft
    let locations: [StorageLocationDTO]
    var unconfirmed: Set<LabelField> = []
    var fromRavelry: Set<LabelField> = []

    var body: some View {
        Section {
            field(.brand, "Brand", text: $draft.brand)
            field(.productLine, "Yarn", text: $draft.productLine)
            field(.colorway, "Colorway", text: $draft.colorway)
            field(.dyeLot, "Dye lot", text: $draft.dyeLot)
        } header: {
            SectionHeader("Label")
        }

        Section {
            Picker(selection: $draft.weight) {
                Text("Unknown").tag(YarnWeight?.none)
                ForEach(YarnWeight.allCases) { Text($0.rawValue).tag(Optional($0)) }
            } label: {
                fieldTitle(.weight, "Weight")
            }
            field(.fiber, "Fiber", text: $draft.fiber)
            field(.yardage, "Yards", text: $draft.yardage, numeric: true)
            field(.meters, "Meters", text: $draft.meters, numeric: true)
            field(.grams, "Grams", text: $draft.grams, numeric: true)
            field(.needleSize, "Needle size", text: $draft.needleSize)
        } header: {
            SectionHeader("Per Skein")
        }

        Section {
            Stepper(value: $draft.skeins, in: 1...999) {
                ValueRow(title: "Skeins") { Text(draft.skeins, format: .number) }
            }
            Picker("Bin", selection: $draft.locationID) {
                Text("Not in a bin").tag(String?.none)
                ForEach(locations) { Text(verbatim: $0.name).tag(Optional($0.id)) }
            }
            TextField("Notes", text: $draft.notes, axis: .vertical)
        } header: {
            SectionHeader("In Your Stash")
        }
    }

    private func field(_ field: LabelField, _ title: LocalizedStringKey, text: Binding<String>,
                       numeric: Bool = false) -> some View {
        LabeledContent {
            // Text fields wrap (vertical axis) so long values stay readable at large text sizes.
            TextField(title, text: text, axis: numeric ? .horizontal : .vertical)
                .lineLimit(numeric ? 1...1 : 1...4)
                // Wrapping fields don't take their name from the placeholder; say it explicitly.
                .accessibilityLabel(Text(title))
                .multilineTextAlignment(.trailing)
                .keyboardType(numeric ? .numberPad : .default)
                .textInputAutocapitalization(field == .dyeLot ? .characters : .words)
                .autocorrectionDisabled()
        } label: {
            fieldTitle(field, title)
        }
    }

    /// The field name, plus a marker when it needs checking or came from Ravelry.
    private func fieldTitle(_ field: LabelField, _ title: LocalizedStringKey) -> some View {
        HStack(spacing: 6) {
            Text(title)
            if unconfirmed.contains(field) {
                Image(systemName: "questionmark.circle.fill")
                    .foregroundStyle(.orange)
                    .accessibilityLabel("Check this")
            } else if fromRavelry.contains(field) {
                Image(systemName: "checkmark.seal.fill")
                    .foregroundStyle(.tint)
                    .accessibilityLabel("From Ravelry")
            }
        }
    }
}
