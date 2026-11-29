import SwiftUI

/// An error message with a red warning icon. The text stays the primary color so it
/// keeps full contrast; red text on white falls below the 4.5:1 minimum.
struct ErrorRow: View {
    let message: String

    var body: some View {
        Label {
            Text(message)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
        }
    }
}
