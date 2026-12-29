import AppKit

/// Picks the screen containing the mouse, falling back to the main screen.
@MainActor
enum ActiveScreen {
    static func containingMouse() -> NSScreen {
        let mouseLocation = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(mouseLocation) }) {
            return screen
        }
        return NSScreen.main ?? NSScreen.screens[0]
    }
}
