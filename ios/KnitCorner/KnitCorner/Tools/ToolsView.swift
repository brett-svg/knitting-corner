import SwiftUI

struct ToolsView: View {
    var body: some View {
        ComingSoonView(
            title: "Tools",
            systemImage: "ruler",
            description: "Needles, hooks, notions, storage locations, and box labels."
        )
    }
}

#Preview { ToolsView().environment(AuthModel(tokens: InMemoryTokenStore())) }
