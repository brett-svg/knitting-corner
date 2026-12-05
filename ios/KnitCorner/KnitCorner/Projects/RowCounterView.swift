import SwiftUI
import UIKit

/// Full-screen row counter: tap anywhere to add a row. Keeps the screen awake while open, ticks
/// with a haptic, and saves a moment after the last tap (and when closed).
struct RowCounterView: View {
    let project: ProjectDTO
    /// Called with the final count when the counter closes.
    let onClose: (Int) -> Void

    @Environment(AuthModel.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @State private var rows: Int
    @State private var saved: Int
    @State private var saveTask: Task<Void, Never>?
    @State private var isConfirmingReset = false
    @State private var saveError: String?

    init(project: ProjectDTO, onClose: @escaping (Int) -> Void) {
        self.project = project
        self.onClose = onClose
        let start = project.rowCount ?? 0
        _rows = State(initialValue: start)
        _saved = State(initialValue: start)
    }

    /// The count is huge so it reads from across the room, and still grows with the reader's text size.
    @ScaledMetric(relativeTo: .largeTitle) private var numberSize: CGFloat = 120
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Text(project.name)
                    .font(.title3.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)

                // The big target: the whole middle of the screen counts a row.
                Button {
                    rows += 1
                    scheduleSave()
                } label: {
                    VStack(spacing: 8) {
                        Text(rows, format: .number)
                            .font(.system(size: numberSize, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .minimumScaleFactor(0.4)
                            .lineLimit(1)
                            .contentTransition(.numericText(value: Double(rows)))
                        Text("Tap to add a row")
                            .font(.headline)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(Color.primary.opacity(0.75))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .background(Brand.accent.opacity(0.1), in: .rect(cornerRadius: 32))
                .padding(.horizontal)
                .accessibilityLabel("Add a row")
                .accessibilityValue(Text("Row \(rows)"))
                .sensoryFeedback(.increase, trigger: rows)

                if let saveError {
                    ErrorRow(message: saveError).padding(.horizontal)
                }

                // Side by side, or stacked when large text wouldn't fit across.
                let buttons = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 16))
                buttons {
                    Button {
                        if rows > 0 { rows -= 1; scheduleSave() }
                    } label: {
                        Label("One Row Back", systemImage: "minus")
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    Button {
                        isConfirmingReset = true
                    } label: {
                        Label("Reset", systemImage: "arrow.counterclockwise")
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil, minHeight: 44)
                    }
                }
                .buttonStyle(.bordered)
                .tint(.primary)
                .padding(.horizontal)
            }
            .padding(.vertical)
            .animation(.snappy, value: rows)
            .navigationTitle("Row Counter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") { close() }
                }
            }
            .confirmationDialog("Reset the row counter to 0?", isPresented: $isConfirmingReset, titleVisibility: .visible) {
                Button("Reset", role: .destructive) { rows = 0; scheduleSave() }
            }
        }
        .tint(Brand.accent)
        // Knitting takes both hands: don't let the screen lock mid-count.
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            flush()
        }
    }

    /// Quick taps send one request, shortly after the last.
    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled else { return }
            await save()
        }
    }

    private func save() async {
        let value = rows
        guard value != saved else { return }
        do {
            try await auth.api.setRowCount(value, forProject: project.id)
            saved = value
            saveError = nil
        } catch {
            saveError = String(localized: "Couldn't save the count. It'll try again on your next tap.")
            auth.handle(error)
        }
    }

    private func flush() {
        saveTask?.cancel()
        let api = auth.api, value = rows, id = project.id
        if value != saved {
            Task { try? await api.setRowCount(value, forProject: id) }
        }
        onClose(value)
    }

    private func close() {
        dismiss()
    }
}
