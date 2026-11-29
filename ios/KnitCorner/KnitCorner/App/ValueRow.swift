import SwiftUI

/// A label on the left and a value on the right, like `LabeledContent`, but the value keeps
/// at least 4.5:1 contrast. The system's default value gray falls just short of that in lists.
struct ValueRow<Value: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let value: Value

    var body: some View {
        LabeledContent {
            value.foregroundStyle(Color.primary.opacity(0.75))
        } label: {
            Text(title)
        }
        // Read as one item ("Skeins, 42"), as the standard LabeledContent is.
        .accessibilityElement(children: .combine)
    }
}
