import SwiftUI

/// Horizontally scrolling weight filter: All, Lace … Bulky.
struct WeightChips: View {
    @Binding var selection: YarnWeight?

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                chip(String(localized: "All"), isSelected: selection == nil) { selection = nil }
                ForEach(YarnWeight.allCases) { weight in
                    chip(weight.rawValue, isSelected: selection == weight) {
                        selection = selection == weight ? nil : weight
                    }
                }
            }
            .padding(.horizontal)
        }
        .scrollIndicators(.hidden)
    }

    private func chip(_ title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        let button = Button(action: { withAnimation(.snappy) { action() } }) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .frame(minHeight: 32)
        }
        .buttonBorderShape(.capsule)
        .accessibilityAddTraits(isSelected ? .isSelected : [])

        return Group {
            if isSelected {
                button.buttonStyle(.borderedProminent)
            } else {
                button.buttonStyle(.bordered)
            }
        }
    }
}
