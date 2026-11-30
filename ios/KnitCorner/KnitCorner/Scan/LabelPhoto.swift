import UIKit
import Vision

/// A label photo prepared once for every use: upright and at most 1280 px on the long edge,
/// matching the website's uploads. Holds the JPEG for the server and a CGImage for on-device reading.
struct LabelPhoto: Identifiable, Equatable {
    let id = UUID()
    let image: UIImage
    let jpeg: Data

    static let maxEdge: CGFloat = 1280

    init?(_ original: UIImage) {
        let scale = min(1, Self.maxEdge / max(original.size.width, original.size.height))
        let size = CGSize(width: (original.size.width * scale).rounded(),
                          height: (original.size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        // Drawing bakes the camera's orientation into the pixels, so Vision and the model see it upright.
        let upright = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            original.draw(in: CGRect(origin: .zero, size: size))
        }
        guard let jpeg = upright.jpegData(compressionQuality: 0.82) else { return nil }
        self.image = upright
        self.jpeg = jpeg
    }

    /// Prepares a photo and turns it so the label's text reads upright.
    ///
    /// The camera decides "which way is up" from the phone's tilt. Pointed straight down at a label
    /// on a table, the phone can't tell, so the photo often comes out sideways or upside down.
    /// The label's printed text is a better guide. Vision reads it at all four rotations, and the
    /// photo is turned to whichever reads best.
    static func prepared(_ original: UIImage) async -> LabelPhoto? {
        guard let photo = LabelPhoto(original), let cgImage = photo.cgImage else { return nil }
        let turn = await TextOrientation.best(for: cgImage)
        guard turn != .up else { return photo }
        return LabelPhoto(UIImage(cgImage: cgImage, scale: 1, orientation: turn))
    }

    var cgImage: CGImage? { image.cgImage }
    var dataURL: String { "data:image/jpeg;base64," + jpeg.base64EncodedString() }

    static func == (lhs: LabelPhoto, rhs: LabelPhoto) -> Bool { lhs.id == rhs.id }
}

/// Finds which rotation makes a photo's text readable.
enum TextOrientation {
    /// The rotation to apply so text reads upright, or `.up` when there's no clear winner
    /// (for example, a photo with little or no text).
    static func best(for image: CGImage) async -> UIImage.Orientation {
        // Straightening is a nicety: if Vision is slow, keep the photo as taken.
        (try? await Deadline.run(seconds: 4) { await bestReading(image) }) ?? .up
    }

    private static func bestReading(_ image: CGImage) async -> UIImage.Orientation {
        async let up = score(image, .up)
        async let down = score(image, .down)
        async let left = score(image, .left)
        async let right = score(image, .right)
        let upScore = await up
        let others: [(UIImage.Orientation, Double)] = [(.down, await down), (.left, await left), (.right, await right)]

        guard let winner = others.max(by: { $0.1 < $1.1 }),
              winner.1 >= 3,                // a few confident words, not noise
              winner.1 > upScore * 1.5      // clearly better than leaving it alone
        else { return .up }
        return winner.0
    }

    /// Total confidence of the text Vision reads when it treats the image as turned this way.
    /// (Vision's orientation and UIImage's use the same names for the same turns.)
    /// Fast recognition is enough to tell readable text from gibberish.
    private static func score(_ image: CGImage, _ orientation: CGImagePropertyOrientation) async -> Double {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .fast
        request.usesLanguageCorrection = false
        guard let observations = try? await request.perform(on: image, orientation: orientation) else { return 0 }
        return observations.reduce(0) { total, observation in
            guard let top = observation.topCandidates(1).first else { return total }
            // Longer runs of confident text count for more than a stray letter.
            return total + Double(top.confidence) * Double(min(top.string.count, 20)) / 5
        }
    }
}
