import SwiftUI
import UIKit

/// Full-screen row counter: tap anywhere to add a row. Keeps the screen awake while open, ticks
/// with a haptic, and saves a moment after the last tap (and when closed).
struct RowCounterView: View {
    let project: ProjectDTO
    /// Called with the final count when the counter closes.
    let onClose: (Int) -> Void

    @Environment(RowCounting.self) private var counting
    @Environment(\.dismiss) private var dismiss
    @State private var isConfirmingReset = false
    @State private var isOnLockScreen = false
    @Environment(\.scenePhase) private var scenePhase

    init(project: ProjectDTO, onClose: @escaping (Int) -> Void) {
        self.project = project
        self.onClose = onClose
    }

    private var rows: Int { counting.rows(for: project.id, server: project.rowCount) }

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
                    counting.add(1, to: project.id, server: project.rowCount)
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
                            .fixedSize(horizontal: false, vertical: true)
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

                if counting.unsentAfterTrying.contains(project.id) {
                    OfflineCountNote().padding(.horizontal)
                }

                // Side by side, or stacked when large text wouldn't fit across.
                let buttons = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 16))
                buttons {
                    Button {
                        counting.add(-1, to: project.id, server: project.rowCount)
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

                if LiveCounter.isAvailable {
                    Button {
                        if isOnLockScreen {
                            LiveCounter.stop()
                            isOnLockScreen = false
                        } else {
                            Task {
                                isOnLockScreen = await LiveCounter.start(projectID: project.id, name: project.name, rows: rows)
                            }
                        }
                    } label: {
                        Label(isOnLockScreen ? "Remove from Lock Screen" : "Count from the Lock Screen",
                              systemImage: isOnLockScreen ? "lock.slash" : "lock.iphone")
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(minHeight: 44)
                    }
                    .tint(.primary)
                    .accessibilityHint("Shows this counter on the Lock Screen and in the Dynamic Island, with a button to add rows.")
                    .accessibilityIdentifier("lockScreenCounter")
                }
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
                Button("Reset", role: .destructive) { counting.set(0, for: project.id) }
            }
        }
        .tint(Brand.accent)
        // Knitting takes both hands: don't let the screen lock mid-count.
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            // This is now the project Siri, the Action Button and Control Center count.
            counting.select(project.id, name: project.name, server: project.rowCount)
            isOnLockScreen = LiveCounter.isShowing(project.id)
        }
        // It may have been closed from the Lock Screen meanwhile.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { isOnLockScreen = LiveCounter.isShowing(project.id) }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            Task { await counting.sendPending() }
            onClose(rows)
        }
    }

    private func close() {
        dismiss()
    }
}

/// Shown under the counter when the count couldn't be sent: it's safe, and will go when it can.
struct OfflineCountNote: View {
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "icloud.slash").accessibilityHidden(true)
            Text("No connection. Your count is saved on this iPhone and will be sent when you're back online.")
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.footnote)
        .foregroundStyle(Color.primary.opacity(0.8))
    }
}
