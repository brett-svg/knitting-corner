import AppIntents

/// What Siri and Spotlight offer without any setup: "Add a row in Purlfolio" and friends.
/// These also appear in the Shortcuts app, where they can be put on the Action Button.
struct CountingShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AddRowIntent(),
            phrases: [
                "Add a row in \(.applicationName)",
                "Count a row in \(.applicationName)",
                "Next row in \(.applicationName)",
            ],
            shortTitle: "Add a Row",
            systemImageName: "plus.circle")
        AppShortcut(
            intent: TakeBackRowIntent(),
            phrases: [
                "Take back a row in \(.applicationName)",
                "Undo a row in \(.applicationName)",
            ],
            shortTitle: "Take Back a Row",
            systemImageName: "minus.circle")
        AppShortcut(
            intent: CurrentRowIntent(),
            phrases: [
                "What row am I on in \(.applicationName)",
                "Current row in \(.applicationName)",
            ],
            shortTitle: "Current Row",
            systemImageName: "number")
    }
}
