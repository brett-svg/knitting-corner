import PDFKit
import SwiftUI
import UIKit

/// Knitting a project from its pattern: the PDF with your notes and row marker, and the row
/// counter along the bottom, so there's no flipping between screens.
struct KnitFromPatternView: View {
    let project: ProjectDTO
    let patternID: String

    @Environment(AuthModel.self) private var auth
    @Environment(RowCounting.self) private var counting
    @State private var fileURL: URL?
    @State private var problem: String?
    @State private var mode = PatternMode.read
    @State private var marker: KnittingNotes.Marker?

    private var notes: KnittingNotes { KnittingNotes(projectID: project.id, patternID: patternID) }
    /// The PDF's pages, so the marker can't run past the last one.
    @State private var pageCount = 1
    private var rows: Int { counting.rows(for: project.id, server: project.rowCount) }

    var body: some View {
        VStack(spacing: 0) {
            content
            counterBar
        }
        .navigationTitle(project.patternName ?? String(localized: "Pattern"))
        .navigationBarTitleDisplayMode(.inline)
        // The pattern needs the room more than the tabs do.
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Mode", selection: $mode) {
                    Label("Read", systemImage: "hand.draw").tag(PatternMode.read)
                    Label("Marker", systemImage: "highlighter").tag(PatternMode.mark)
                    Label("Notes", systemImage: "pencil.tip").tag(PatternMode.draw)
                }
                .pickerStyle(.segmented)
                .labelStyle(.iconOnly)
                .frame(maxWidth: 200)
                .accessibilityIdentifier("patternMode")
            }
        }
        .task {
            marker = notes.marker
            counting.select(project.id, name: project.name, server: project.rowCount)
            await load()
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            Task { await counting.sendPending() }
        }
    }

    @ViewBuilder private var content: some View {
        if let fileURL {
            AnnotatedPDFView(url: fileURL, notes: notes, mode: mode, marker: $marker)
                .overlay(alignment: .top) { hint }
        } else if let problem {
            ContentUnavailableView {
                Label("No Pattern PDF", systemImage: "doc.richtext")
            } description: {
                Text(problem)
            } actions: {
                Button("Try Again") { Task { await load() } }
            }
            .frame(maxHeight: .infinity)
        } else {
            VStack(spacing: 12) {
                ProgressView()
                Text("Opening the pattern…")
            }
            .frame(maxHeight: .infinity)
        }
    }

    /// What the current mode does, until the person has used it.
    @ViewBuilder private var hint: some View {
        let text: LocalizedStringKey? = switch mode {
        case .read: nil
        case .mark: marker == nil ? "Tap a line to put the row marker under it." : "Tap a line to move the marker there."
        case .draw: "Write or highlight with your finger or Apple Pencil. Saved on this iPhone."
        }
        if let text {
            Text(text)
                .font(.footnote.weight(.medium))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.regularMaterial, in: .capsule)
                .padding(.top, 8)
                .padding(.horizontal)
                .allowsHitTesting(false)
        }
    }

    // MARK: Counter and marker controls

    private var counterBar: some View {
        VStack(spacing: 10) {
            if counting.unsentAfterTrying.contains(project.id) {
                OfflineCountNote()
            }
            HStack(spacing: 12) {
                Button {
                    counting.add(-1, to: project.id, server: project.rowCount)
                } label: {
                    Image(systemName: "minus").frame(width: 44, height: 44)
                }
                .buttonStyle(.bordered)
                .tint(.primary)
                .accessibilityLabel("Take back a row")

                VStack(spacing: 0) {
                    Text("Row").font(.caption.weight(.semibold)).foregroundStyle(Color.primary.opacity(0.75))
                    Text(rows, format: .number)
                        .font(.system(.title, design: .rounded).weight(.bold))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(rows)))
                }
                .frame(minWidth: 64)
                .accessibilityElement(children: .combine)

                Button {
                    counting.add(1, to: project.id, server: project.rowCount)
                    // Knitting the next row usually means reading the next line.
                    if marker != nil { moveMarker(by: 1) }
                } label: {
                    // Drawn here rather than .borderedProminent, which keeps its label to one line.
                    HStack(spacing: 8) {
                        Image(systemName: "plus").accessibilityHidden(true)
                        Text("Add a Row")
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .padding(.vertical, 4)
                    .background(Brand.accent, in: .capsule)
                    .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("patternAddRow")
                .sensoryFeedback(.increase, trigger: rows)
            }
            // Hidden while drawing: the pen picker floats over this corner, and it isn't needed then.
            if marker != nil, mode != .draw {
                HStack(spacing: 12) {
                    Button { moveMarker(by: -1) } label: {
                        Label("Previous Line", systemImage: "chevron.up")
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(.rect)
                    }
                    Button { moveMarker(by: 1) } label: {
                        Label("Next Line", systemImage: "chevron.down")
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .trailing)
                            .contentShape(.rect)
                    }
                }
                .font(.subheadline.weight(.medium))
                .buttonStyle(.borderless)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
        // Solid, not a material: the pattern's colours showing through made the buttons hard to read.
        .background(Color(uiColor: .systemBackground))
        .overlay(alignment: .top) { Divider() }
        .animation(.snappy, value: rows)
    }

    /// One line is about 2.2% of a page; past the bottom it carries on at the top of the next.
    private func moveMarker(by lines: Int) {
        guard var next = marker else { return }
        next.y += Double(lines) * 0.022
        if next.y > 0.98 {
            guard next.page + 1 < pageCount else { return }  // the end of the pattern
            next.page += 1
            next.y = 0.08
        }
        if next.y < 0.03, next.page > 0 { next.page -= 1; next.y = 0.95 }
        next.y = min(0.98, max(0.03, next.y))
        marker = next
        notes.save(next)
    }

    private func open(_ url: URL) {
        pageCount = max(1, PDFDocument(url: url)?.pageCount ?? 1)
        fileURL = url
    }

    private func load() async {
        problem = nil
        if let cached = PatternPDFCache.cached(patternID: patternID) {
            open(cached)
            return
        }
        do {
            let pattern = try await auth.api.pattern(id: patternID)
            guard let path = pattern.pdfUrl else {
                problem = String(localized: "This pattern has no PDF yet. Add one from the pattern's Edit screen.")
                return
            }
            let data = try await auth.api.downloadData(path: path)
            open(try PatternPDFCache.store(data, patternID: patternID))
        } catch {
            problem = error.localizedDescription
            auth.handle(error)
        }
    }
}
