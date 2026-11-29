import SwiftUI

/// A yarn's photo, loaded with the sign-in token. Shows the colorway swatch while loading,
/// when there's no photo, or if loading fails, so the grid is never full of gray boxes.
struct YarnPhoto: View {
    let path: String?
    let swatchHexes: [String]

    @Environment(AuthModel.self) private var auth

    var body: some View {
        // `Color.clear` takes the size the parent offers; the image fills it and is clipped,
        // so photos of any shape crop neatly instead of changing the card's size.
        Color.clear
            .overlay {
                if let request = auth.api.fileRequest(path: path) {
                    AsyncImage(request: request, transaction: Transaction(animation: .easeOut(duration: 0.2))) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFill()
                        } else {
                            Swatch.gradient(swatchHexes)
                        }
                    }
                } else {
                    Swatch.gradient(swatchHexes)
                }
            }
            .clipped()
            .accessibilityHidden(true)
    }
}
