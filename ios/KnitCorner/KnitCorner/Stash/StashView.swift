import SwiftUI

struct StashView: View {
    var body: some View {
        ComingSoonView(
            title: "Stash",
            systemImage: "basket",
            description: "Browse your yarn by color and weight, and scan new skeins."
        )
    }
}

#Preview { StashView().environment(AuthModel(tokens: InMemoryTokenStore())) }
