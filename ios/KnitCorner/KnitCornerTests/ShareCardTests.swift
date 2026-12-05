import Foundation
import Testing
import UIKit
@testable import KnitCorner

@MainActor
struct ShareCardTests {
    @Test func rendersAPortraitImage() throws {
        let json = #"{"id":"p","name":"Featherweight Cardigan","status":"Completed","progress":1,"yarnIds":[],"hero":"linear-gradient(#FFE4E6, #FDBA74, #C084FC)","updatedAt":"2026-12-01","recipient":null,"giftDate":null,"finishedAt":"2026-12-02","patternName":"Featherweight"}"#
        let project = try JSONDecoder().decode(ProjectDTO.self, from: Data(json.utf8))
        let card = ProjectShareCard(project: project, yarnNames: ["Azul Profundo", "Hayloft"], photo: nil)
        let data = try #require(card.png())
        let image = try #require(UIImage(data: data))
        #expect(image.size.width * image.scale == 1080)
        #expect(image.size.height * image.scale == 1350)
        // For a look: the newest one is kept in the test run's temporary folder.
        try data.write(to: URL.temporaryDirectory.appending(path: "share-card.png"))
        print("SHARE-CARD: \(URL.temporaryDirectory.appending(path: "share-card.png").path())")
    }
}
