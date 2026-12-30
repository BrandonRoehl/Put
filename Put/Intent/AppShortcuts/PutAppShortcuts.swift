import AppIntents
import Foundation

/// Zero-configuration App Shortcuts phrases for Open Put and Get Latest Register.
nonisolated struct PutAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenPutIntent(),
            phrases: [
                "Open \(.applicationName)",
                "Show \(.applicationName)",
                "Open \(.applicationName) overlay",
            ],
            shortTitle: "Open Put",
            systemImageName: "clipboard"
        )
        AppShortcut(
            intent: GetLatestRegisterIntent(),
            phrases: [
                "Get latest register from \(.applicationName)",
                "Get latest \(.applicationName) register",
                "Get latest clipboard item from \(.applicationName)",
            ],
            shortTitle: "Get Latest Register",
            systemImageName: "clock.arrow.circlepath"
        )
    }
}
