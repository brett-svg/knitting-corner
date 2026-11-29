import SwiftUI

/// Placeholder for a section that isn't built yet.
struct ComingSoonView: View {
    let title: LocalizedStringKey
    let systemImage: String
    let description: LocalizedStringKey

    var body: some View {
        NavigationStack {
            ContentUnavailableView {
                Label(title, systemImage: systemImage)
            } description: {
                Text(description)
            }
            .navigationTitle(title)
            .toolbar { AccountToolbarItem() }
        }
    }
}
