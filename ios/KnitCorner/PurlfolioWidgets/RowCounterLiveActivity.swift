import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// The row counter on the Lock Screen and in the Dynamic Island, with +1 and −1 buttons.
struct RowCounterLiveActivity: Widget {
    /// The app's purple (Brand.accent), bright enough on black for white text.
    static let purple = Color(red: 0.49, green: 0.23, blue: 0.93)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RowCounterAttributes.self) { context in
            LockScreenCounter(context: context)
                .activityBackgroundTint(Color(red: 0.18, green: 0.01, blue: 0.44).opacity(0.9))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let project = ProjectEntity(id: context.attributes.projectID, name: context.attributes.projectName)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(context.attributes.projectName)
                        .font(.headline)
                        .lineLimit(2)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.state.rows, format: .number)
                        .font(.system(.largeTitle, design: .rounded).weight(.bold))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(context.state.rows)))
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 12) {
                        Button(intent: TakeBackRowIntent(project: project)) {
                            Label("Back", systemImage: "minus").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .tint(.white)
                        Button(intent: AddRowIntent(project: project)) {
                            Label("Add a Row", systemImage: "plus").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Self.purple)
                    }
                }
            } compactLeading: {
                Image(systemName: "number").accessibilityLabel("Row")
            } compactTrailing: {
                Text(context.state.rows, format: .number).monospacedDigit()
            } minimal: {
                Text(context.state.rows, format: .number).monospacedDigit()
            }
        }
    }
}

private struct LockScreenCounter: View {
    let context: ActivityViewContext<RowCounterAttributes>

    var body: some View {
        let project = ProjectEntity(id: context.attributes.projectID, name: context.attributes.projectName)
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(context.attributes.projectName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text("Row \(context.state.rows)")
                    .font(.system(.largeTitle, design: .rounded).weight(.bold))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(context.state.rows)))
            }
            .foregroundStyle(.white)
            Spacer()
            Button(intent: TakeBackRowIntent(project: project)) {
                Image(systemName: "minus")
                    .font(.title3.weight(.semibold))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.bordered)
            .tint(.white)
            .accessibilityLabel("Take back a row")
            Button(intent: AddRowIntent(project: project)) {
                Image(systemName: "plus")
                    .font(.title.weight(.bold))
                    .frame(width: 56, height: 56)
            }
            .buttonStyle(.borderedProminent)
            .tint(.white)
            .foregroundStyle(Color(red: 0.36, green: 0.13, blue: 0.71))
            .accessibilityLabel("Add a row")
        }
        .padding()
        .overlay(alignment: .topTrailing) {
            Button(intent: StopCountingOnLockScreenIntent()) {
                Image(systemName: "xmark").font(.caption.weight(.bold)).padding(6)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white.opacity(0.8))
            .accessibilityLabel("Stop counting on the Lock Screen")
        }
    }
}
