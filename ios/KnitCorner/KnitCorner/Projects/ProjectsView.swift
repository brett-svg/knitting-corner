import SwiftUI

struct ProjectsView: View {
    var body: some View {
        ComingSoonView(
            title: "Projects",
            systemImage: "list.bullet.clipboard",
            description: "Track what's planned, on the needles, and finished."
        )
    }
}

#Preview { ProjectsView().environment(AuthModel(tokens: InMemoryTokenStore())) }
