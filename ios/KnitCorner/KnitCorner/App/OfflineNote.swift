import SwiftUI

/// "You're offline": shown above a list that came from the copy saved on the phone.
struct OfflineNote: View {
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "wifi.slash").accessibilityHidden(true)
            Text("You're offline. Showing what was saved on this iPhone; changes need a connection.")
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.footnote)
        .foregroundStyle(Color.primary.opacity(0.8))
    }
}
