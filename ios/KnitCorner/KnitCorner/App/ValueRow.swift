import SwiftUI

/// A label on the left and a value on the right, like `LabeledContent`, but the value keeps
/// at least 4.5:1 contrast. The system's default value gray falls just short of that in lists.
struct ValueRow<Value: View>: View {
    private let title: Text
    private let value: Value

    init(title: LocalizedStringKey, @ViewBuilder value: () -> Value) {
        self.title = Text(title)
        self.value = value()
    }

    /// For titles that come from data (e.g. a project name) and must not be translated.
    init(verbatim title: String, @ViewBuilder value: () -> Value) {
        self.title = Text(verbatim: title)
        self.value = value()
    }

    var body: some View {
        LabeledContent {
            value.foregroundStyle(Color.primary.opacity(0.75))
        } label: {
            title
        }
        // Read as one item ("Skeins, 42"), as the standard LabeledContent is.
        .accessibilityElement(children: .combine)
    }
}
