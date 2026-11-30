import SwiftUI

/// Brand colors from UI.md. Use them for accents (icons, progress, highlights), never behind text.
enum Brand {
    /// The app's name as people see it. Change it here and in the build setting
    /// INFOPLIST_KEY_CFBundleDisplayName (the Home Screen label) together.
    nonisolated static let appName = "Purlfolio"

    /// The app's violet accent (Assets › AccentColor; lighter lavender in dark mode). Applied explicitly
    /// with `.tint` on presented sheets, which don't reliably inherit the global accent.
    static let accent = Color("AccentColor")

    /// The signature pink → lavender → blue gradient.
    static let gradient = LinearGradient(
        colors: [Color(red: 1.0, green: 0.478, blue: 0.851),   // #FF7AD9
                 Color(red: 0.753, green: 0.518, blue: 0.988), // #C084FC
                 Color(red: 0.376, green: 0.647, blue: 0.980)], // #60A5FA
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}
