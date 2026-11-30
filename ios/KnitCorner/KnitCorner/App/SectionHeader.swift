import SwiftUI

/// A list section header with text dark enough to pass 4.5:1 contrast. The system's default header
/// gray lands just under that on the grouped background. Use as `Section { … } header: { SectionHeader("…") }`.
struct SectionHeader: View {
    let title: LocalizedStringKey
    init(_ title: LocalizedStringKey) { self.title = title }

    var body: some View {
        Text(title)
            // An explicit text style so the header scales with Dynamic Type everywhere,
            // rather than inheriting whatever the container sets.
            .font(.headline)
            .textCase(nil)
            .foregroundStyle(Color.primary.opacity(0.75))
            .accessibilityAddTraits(.isHeader)
    }
}
