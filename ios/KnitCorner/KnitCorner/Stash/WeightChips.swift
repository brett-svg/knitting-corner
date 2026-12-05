import SwiftUI

/// Horizontally scrolling weight filter: All, Lace … Bulky.
struct WeightChips: View {
    @Binding var selection: YarnWeight?
    /// Which weights to offer (all by default).
    var options: [YarnWeight] = YarnWeight.allCases
    /// Whether there's an "All" chip; without it, tapping the chosen weight keeps it chosen.
    var showsAll = true

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                if showsAll {
                    chip(String(localized: "All"), isSelected: selection == nil) { selection = nil }
                }
                ForEach(options) { weight in
                    chip(weight.rawValue, isSelected: selection == weight) {
                        selection = selection == weight && showsAll ? nil : weight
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
