import PDFKit
import PencilKit
import SwiftUI
import UIKit

/// What a touch on the pattern does.
enum PatternMode: String, CaseIterable, Identifiable {
    /// Scroll and zoom.
    case read
    /// Tap to move the row marker there.
    case mark
    /// Draw notes with a finger or Apple Pencil.
    case draw

    var id: Self { self }
}

/// The pattern PDF with this project's notes drawn on each page and its row marker.
///
/// PDFKit gives each visible page an overlay view (`PDFPageOverlayViewProvider`); ours holds a
/// PencilKit canvas for the notes and the marker band, so both stay put as you scroll and zoom.
struct AnnotatedPDFView: UIViewRepresentable {
    let url: URL
    let notes: KnittingNotes
    let mode: PatternMode
    @Binding var marker: KnittingNotes.Marker?

    func makeCoordinator() -> Coordinator { Coordinator(notes: notes) }

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.pageOverlayViewProvider = context.coordinator
        view.document = PDFDocument(url: url)
        context.coordinator.pdfView = view
        context.coordinator.onMarkerMoved = { marker = $0 }
        context.coordinator.setMarker(marker)
        // Start where the marker is.
        if let marker, let page = view.document?.page(at: marker.page) {
            // After the first layout, so the page has a size to scroll within.
            Task { @MainActor in
                let bounds = page.bounds(for: view.displayBox)
                let point = CGPoint(x: 0, y: bounds.height * (1 - marker.y) + bounds.height * 0.15)
                view.go(to: PDFDestination(page: page, at: point))
            }
        }
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        context.coordinator.onMarkerMoved = { marker = $0 }
        context.coordinator.setMarker(marker)
        context.coordinator.setMode(mode)
    }

    static func dismantleUIView(_ view: PDFView, coordinator: Coordinator) {
        coordinator.saveAll()
    }

    @MainActor
    final class Coordinator: NSObject, PDFPageOverlayViewProvider {
        let notes: KnittingNotes
        weak var pdfView: PDFView?
        var onMarkerMoved: (KnittingNotes.Marker?) -> Void = { _ in }
        private(set) var marker: KnittingNotes.Marker?
        private var mode = PatternMode.read
        private var overlays: [Int: PageOverlay] = [:]
        private let toolPicker = PKToolPicker()

        init(notes: KnittingNotes) {
            self.notes = notes
        }

        func pdfView(_ view: PDFView, overlayViewFor page: PDFPage) -> UIView? {
            guard let index = view.document?.index(for: page) else { return nil }
            let overlay = overlays[index] ?? PageOverlay(page: index, drawing: notes.drawing(page: index))
            // Saved after every stroke: if iOS closes the app in the background, nothing is lost.
            overlay.onDrawingChanged = { [notes] page, drawing in notes.save(drawing, page: page) }
            overlay.onTap = { [weak self] page, y in self?.placeMarker(page: page, y: y) }
            overlays[index] = overlay
            overlay.apply(mode: mode, marker: marker, toolPicker: toolPicker)
            return overlay
        }

        func pdfView(_ view: PDFView, willEndDisplayingOverlayView overlayView: UIView, for page: PDFPage) {
            guard let overlay = overlayView as? PageOverlay else { return }
            notes.save(overlay.canvas.drawing, page: overlay.page)
        }

        func setMode(_ new: PatternMode) {
            guard new != mode else { return }
            if mode == .draw { saveAll() }
            mode = new
            // Lets touches reach the canvases while drawing.
            pdfView?.isInMarkupMode = new == .draw
            for overlay in overlays.values { overlay.apply(mode: new, marker: marker, toolPicker: toolPicker) }
            if new != .draw { toolPicker.setVisible(false, forFirstResponder: UIView()) }
        }

        func setMarker(_ new: KnittingNotes.Marker?) {
            guard new != marker else { return }
            marker = new
            for overlay in overlays.values { overlay.apply(mode: mode, marker: new, toolPicker: toolPicker) }
        }

        private func placeMarker(page: Int, y: Double) {
            let new = KnittingNotes.Marker(page: page, y: y)
            setMarker(new)
            notes.save(new)
            onMarkerMoved(new)
        }

        func saveAll() {
            for overlay in overlays.values { notes.save(overlay.canvas.drawing, page: overlay.page) }
        }
    }
}

/// One page's layer: the notes canvas, the row marker, and a tap target for placing the marker.
final class PageOverlay: UIView, PKCanvasViewDelegate {
    let page: Int
    let canvas = PKCanvasView()
    var onTap: (Int, Double) -> Void = { _, _ in }
    var onDrawingChanged: (Int, PKDrawing) -> Void = { _, _ in }
    private let band = UIView()
    private let line = UIView()
    private var markerY: Double?
    private lazy var tap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))

    init(page: Int, drawing: PKDrawing?) {
        self.page = page
        super.init(frame: .zero)
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.drawingPolicy = .anyInput  // finger or Pencil
        if let drawing { canvas.drawing = drawing }
        canvas.delegate = self  // set after loading, so the saved drawing isn't written straight back
        addSubview(canvas)

        // A highlighter band over the current line, with a firm edge under it.
        band.backgroundColor = UIColor(red: 1, green: 0.85, blue: 0.2, alpha: 0.28)
        band.isUserInteractionEnabled = false
        line.backgroundColor = UIColor(red: 0.49, green: 0.23, blue: 0.93, alpha: 0.9)
        band.addSubview(line)
        addSubview(band)
        band.isAccessibilityElement = true
        band.accessibilityLabel = String(localized: "Row marker")
        addGestureRecognizer(tap)
    }

    required init?(coder: NSCoder) { fatalError("Not used from storyboards") }

    func apply(mode: PatternMode, marker: KnittingNotes.Marker?, toolPicker: PKToolPicker) {
        // Reading: touches go to the PDF (scroll, zoom). Marking: taps come here. Drawing: the canvas.
        isUserInteractionEnabled = mode != .read
        tap.isEnabled = mode == .mark
        canvas.isUserInteractionEnabled = mode == .draw
        if mode == .draw {
            toolPicker.addObserver(canvas)
            toolPicker.setVisible(true, forFirstResponder: canvas)
            // The pen and colour picker only shows for the active (first responder) canvas.
            if window != nil { canvas.becomeFirstResponder() }
        } else {
            toolPicker.removeObserver(canvas)
            if canvas.isFirstResponder { canvas.resignFirstResponder() }
        }
        markerY = marker?.page == page ? marker?.y : nil
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        canvas.frame = bounds
        guard let markerY else { band.isHidden = true; return }
        band.isHidden = false
        // About one line of a typical pattern.
        let height = max(18, bounds.height * 0.022)
        band.frame = CGRect(x: 0, y: bounds.height * markerY - height, width: bounds.width, height: height)
        line.frame = CGRect(x: 0, y: height - 2, width: bounds.width, height: 2)
    }

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        onDrawingChanged(page, canvasView.drawing)
    }

    @objc private func tapped(_ gesture: UITapGestureRecognizer) {
        guard bounds.height > 0 else { return }
        // A tap on a line puts the marker's edge just under it.
        let y = (gesture.location(in: self).y / bounds.height) + 0.008
        onTap(page, min(1, max(0.02, y)))
    }
}
