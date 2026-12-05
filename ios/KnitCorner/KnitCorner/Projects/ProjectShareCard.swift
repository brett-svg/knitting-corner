import CoreTransferable
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// A picture of a project to send or post: its photo (or colours), name, pattern, yarn, and when it
/// was finished, with a small "Made with Purlfolio" at the bottom.
struct ProjectShareCard: View {
    let project: ProjectDTO
    let yarnNames: [String]
    let photo: UIImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if let photo {
                    Image(uiImage: photo).resizable().scaledToFill()
                } else {
                    Swatch.gradient(project.heroHexes)
                }
            }
            .frame(width: 360, height: 270)
            .clipped()

            VStack(alignment: .leading, spacing: 8) {
                Text(project.status == .completed ? "Finished!" : "On the needles")
                    .font(.caption.weight(.bold))
                    .textCase(.uppercase)
                    .foregroundStyle(Brand.accent)
                Text(project.name)
                    .font(.system(.title, design: .serif).weight(.bold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                if let pattern = project.patternName {
                    Text("Pattern: \(pattern)").font(.subheadline)
                }
                if !yarnNames.isEmpty {
                    Text("Yarn: \(yarnNames.prefix(3).joined(separator: ", "))")
                        .font(.subheadline)
                        .lineLimit(2)
                }
                if let finished = project.finished {
                    Text("Finished \(finished.formatted(date: .long, time: .omitted))")
                        .font(.subheadline)
                        .foregroundStyle(Color.black.opacity(0.7))
                }
                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    Image(systemName: "heart.fill").foregroundStyle(Brand.accent)
                    Text("Made with \(Brand.appName)")
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.black.opacity(0.7))
            }
            .foregroundStyle(Color.black)
            .padding(20)
            .frame(width: 360, height: 180, alignment: .topLeading)
        }
        .background(Color.white)
        // Always light: the picture goes to people whose phones may be in either mode.
        .environment(\.colorScheme, .light)
    }

    /// A 1080 × 1350 PNG (the 4:5 shape photo apps show best).
    @MainActor func png() -> Data? {
        let renderer = ImageRenderer(content: self.frame(width: 360, height: 450))
        renderer.scale = 3
        return renderer.uiImage?.pngData()
    }
}

/// What ShareLink hands to Messages, Photos, Instagram…: the card as an image, drawn only when
/// the person actually shares.
struct SharedProjectImage: Transferable {
    let project: ProjectDTO
    let yarnNames: [String]
    let photoData: Data?

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { item in
            let data = await MainActor.run {
                ProjectShareCard(project: item.project, yarnNames: item.yarnNames,
                                 photo: item.photoData.flatMap(UIImage.init(data:))).png()
            }
            guard let data else { throw CocoaError(.fileWriteUnknown) }
            return data
        }
        .suggestedFileName { "\($0.project.name).png" }
    }
}
