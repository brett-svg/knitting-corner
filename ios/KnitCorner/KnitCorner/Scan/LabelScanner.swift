import Foundation
import Observation
import os

/// Runs "add yarn by scanning a label": photos → read → Ravelry → review → save.
///
/// Reading prefers the phone (fast, offline, private) and falls back to the server's Claude
/// scan when the phone can't read labels or finds nothing usable. Ravelry matching is best
/// effort: if it fails, the person just reviews what was read.
@Observable
final class LabelScanner {
    enum Phase: Equatable {
        case capturing
        case reading(String)
        case reviewing
        case saving
        case saved(skeins: Int, merged: Bool)
    }

    enum Source: Equatable {
        case onDevice, claude, manual
    }

    private(set) var phase = Phase.capturing
    var front: LabelPhoto?
    var back: LabelPhoto?
    var draft = LabelDraft()
    private(set) var source: Source?
    private(set) var ravelryMatch: RavelryYarnDTO?
    private(set) var fromRavelry: Set<LabelField> = []
    private(set) var unconfirmed: Set<LabelField> = []
    private(set) var duplicate: DuplicateYarn?
    var errorMessage: String?

    private let logger = Logger(subsystem: "com.brettmeadors.KnitCorner", category: "Scan")

    var photos: [LabelPhoto] { [front, back].compactMap { $0 } }

    // MARK: Reading

    func read(api: APIClient, reader: any LabelReader) async {
        guard !photos.isEmpty else { return }
        errorMessage = nil

        if reader.isAvailable {
            phase = .reading(String(localized: "Reading the label on your iPhone…"))
            do {
                let images = photos.compactMap(\.cgImage)
                // Past this, give up and let the server read it.
                let reading = try await Deadline.run(seconds: 25) { try await reader.read(images) }
                if reading.label.brand != nil || reading.label.productLine != nil {
                    draft.apply(reading.label)
                    source = .onDevice
                    unconfirmed = LabelDraft.unconfirmedFields(in: reading.label,
                                                              recognizedText: reading.recognizedText)
                    phase = .reading(String(localized: "Matching on Ravelry…"))
                    await matchOnRavelry(api: api)
                    phase = .reviewing
                    return
                }
                logger.info("On-device read found no brand or line; asking the server")
            } catch {
                logger.error("On-device read failed: \(error); asking the server")
            }
        }

        phase = .reading(String(localized: "Reading the label…"))
        do {
            let result = try await api.scanLabel(images: photos.map(\.dataURL))
            draft.apply(result.label)
            source = .claude
            unconfirmed = []
            applyRavelry(result.ravelry)
        } catch {
            source = .manual
            errorMessage = String(localized: "Couldn't read the label. Fill in what you can see.")
                + " " + (error.localizedDescription)
        }
        phase = .reviewing
    }

    /// Skip reading and type everything in.
    func enterManually() {
        source = .manual
        unconfirmed = []
        phase = .reviewing
    }

    private func matchOnRavelry(api: APIClient) async {
        do {
            let resolved = try await api.resolveOnRavelry(draft.label)
            let keepSkeins = draft.skeins, keepBin = draft.locationID, keepNotes = draft.notes
            draft.apply(resolved.label)
            draft.skeins = keepSkeins; draft.locationID = keepBin; draft.notes = keepNotes
            applyRavelry(resolved.ravelry)
        } catch {
            // Older server without the endpoint, offline, or Ravelry down: keep what was read.
            logger.info("Ravelry match skipped: \(error)")
        }
    }

    private func applyRavelry(_ match: RavelryMatchDTO) {
        ravelryMatch = match.yarn
        fromRavelry = Set(LabelField.allCases.filter { match.overrides.contains($0.serverKey) })
        // Ravelry's value is canonical; no need to ask the person to check it.
        unconfirmed.subtract(fromRavelry)
    }

    // MARK: Saving

    func save(api: APIClient, force: Bool = false) async {
        guard draft.canSave else {
            errorMessage = String(localized: "Add at least a brand, yarn line or colorway.")
            return
        }
        phase = .saving
        errorMessage = nil
        let notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let request = SaveYarnRequest(label: draft.label, skeins: draft.skeins,
                                      images: photos.map(\.dataURL), locationId: draft.locationID,
                                      notes: notes.isEmpty ? nil : notes,
                                      ravelryYarnId: ravelryMatch?.id, force: force)
        do {
            switch try await api.saveYarn(request) {
            case .saved:
                phase = .saved(skeins: draft.skeins, merged: false)
            case .duplicate(let existing):
                duplicate = existing
                phase = .reviewing
            }
        } catch {
            errorMessage = error.localizedDescription
            phase = .reviewing
        }
    }

    /// Adds this scan's skeins to the yarn already in the stash instead of creating a second entry.
    func addToDuplicate(api: APIClient) async {
        guard let duplicate else { return }
        phase = .saving
        errorMessage = nil
        do {
            try await api.setSkeins(duplicate.skeins + draft.skeins, forYarn: duplicate.id)
            phase = .saved(skeins: draft.skeins, merged: true)
        } catch {
            errorMessage = error.localizedDescription
            phase = .reviewing
        }
    }

    func dismissDuplicate() { duplicate = nil }

    /// Ready for the next skein. Keeps the bin, since a scanning session usually fills one bin.
    func startOver() {
        let bin = draft.locationID
        front = nil; back = nil
        draft = LabelDraft()
        draft.locationID = bin
        source = nil; ravelryMatch = nil; fromRavelry = []; unconfirmed = []
        duplicate = nil; errorMessage = nil
        phase = .capturing
    }
}
