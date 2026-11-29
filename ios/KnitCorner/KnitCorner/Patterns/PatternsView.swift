import SwiftUI

struct PatternsView: View {
    var body: some View {
        ComingSoonView(
            title: "Patterns",
            systemImage: "book.pages",
            description: "Your pattern library, matched against your stash."
        )
    }
}

#Preview { PatternsView().environment(AuthModel(tokens: InMemoryTokenStore())) }
