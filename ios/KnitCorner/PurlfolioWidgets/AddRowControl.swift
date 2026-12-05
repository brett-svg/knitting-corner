import AppIntents
import SwiftUI
import WidgetKit

/// A Control Center (and Lock Screen, and Action Button) button that adds a row to the project
/// whose counter was opened last.
struct AddRowControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.brettmeadors.KnitCorner.addRow") {
            ControlWidgetButton(action: AddRowIntent()) {
                Label("Add a Row", systemImage: "plus.circle")
            }
        }
        .displayName("Add a Row")
        .description("Adds a row to the project you're counting in Purlfolio.")
    }
}
