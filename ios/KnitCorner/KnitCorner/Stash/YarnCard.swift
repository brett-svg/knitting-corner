import SwiftUI

/// One skein in the grid: a big photo, then brand and colorway, with a skein count badge.
struct YarnCard: View {
    let yarn: StashYarn

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            YarnPhoto(path: yarn.imagePath, swatchHexes: yarn.swatchHexes)
                .aspectRatio(1, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 16))
                .overlay(alignment: .topLeading) {
                    if yarn.reserved {
                        Text("Reserved")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(.regularMaterial, in: .capsule)
                            .padding(8)
                    }
                }

            VStack(alignment: .leading, spacing: 2) {
                Text(yarn.name.headline)
                    .font(.subheadline.weight(.semibold))
                if !yarn.name.subtitle.isEmpty {
                    Text(yarn.name.subtitle)
                        .font(.footnote)
                        .foregroundStyle(Color.primary.opacity(0.75))
                }
                Text(detailLine)
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(Color.primary.opacity(0.75))
            }
            // Grid rows can squeeze cells vertically; never let the text be cut short.
            .fixedSize(horizontal: false, vertical: true)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(.isButton)
    }

    /// "3 skeins · 630 yds · Worsted"
    private var detailLine: String {
        [Plural.skeins(yarn.skeins), yarn.totalYardage > 0 ? Yardage.text(yarn.totalYardage) : "", yarn.weight]
            .filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var accessibilityText: String {
        var parts = [yarn.name.spoken]
        if !yarn.weight.isEmpty { parts.append(yarn.weight) }
        parts.append(Plural.skeins(yarn.skeins))
        if yarn.reserved { parts.append(String(localized: "Reserved")) }
        return parts.joined(separator: ", ")
    }
}
