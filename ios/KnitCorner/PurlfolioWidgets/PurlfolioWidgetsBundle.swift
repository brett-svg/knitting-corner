import SwiftUI
import WidgetKit

/// Purlfolio's system surfaces: the Lock Screen row counter and the Control Center button.
@main
struct PurlfolioWidgetsBundle: WidgetBundle {
    var body: some Widget {
        RowCounterLiveActivity()
        AddRowControl()
    }
}
