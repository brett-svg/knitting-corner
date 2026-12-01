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

extension View {
    /// Section footer text in the darker gray SectionHeader uses: the system footer gray falls just
    /// under 4.5:1 contrast and fails the accessibility audit.
    /// It also grows vertically, so long footers wrap instead of being cut off at large text sizes.
    func footerStyle() -> some View {
        foregroundStyle(Color.primary.opacity(0.75))
            .fixedSize(horizontal: false, vertical: true)
    }
}
