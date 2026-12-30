import AppKit
import SwiftUI

/// Application-level state and actions needed to bring the Settings window forward.
protocol SettingsApplicationControlling: AnyObject {
    var isHidden: Bool { get }
    var windows: [NSWindow] { get }
    func activate(ignoringOtherApps flag: Bool)
    func unhide(_ sender: Any?)
}

extension NSApplication: SettingsApplicationControlling {}

/// Resolves SwiftUI's Settings scene action for AppKit menu commands.
final class SettingsSceneOpener {
    static let settingsWindowIdentifier = NSUserInterfaceItemIdentifier(
        "com_apple_SwiftUI_Settings_window"
    )

    private let application: any SettingsApplicationControlling
    private let openSettingsWindow: () -> Void
    private let scheduleAfterCurrentTurn: (@escaping @MainActor () -> Void) -> Void
    private let readiness: () -> Bool

    private var host: NSHostingView<SettingsSceneBridge>?

    var isReady: Bool {
        readiness()
    }

    init(application: any SettingsApplicationControlling = NSApplication.shared) {
        let actionBox = SettingsOpenActionBox()
        let host = NSHostingView(
            rootView: SettingsSceneBridge { actionBox.action = $0 }
        )
        host.frame = NSRect(x: 0, y: 0, width: 1, height: 1)
        host.layoutSubtreeIfNeeded()
        self.host = host
        self.application = application
        self.openSettingsWindow = { actionBox.action?() }
        self.scheduleAfterCurrentTurn = { work in
            DispatchQueue.main.async {
                work()
            }
        }
        self.readiness = { actionBox.action != nil }
    }

    init(
        application: any SettingsApplicationControlling,
        openSettingsWindow: @escaping () -> Void,
        scheduleAfterCurrentTurn: @escaping (@escaping @MainActor () -> Void) -> Void = { work in
            DispatchQueue.main.async {
                work()
            }
        }
    ) {
        self.application = application
        self.openSettingsWindow = openSettingsWindow
        self.scheduleAfterCurrentTurn = scheduleAfterCurrentTurn
        self.readiness = { true }
    }

    func open() {
        if application.isHidden {
            application.unhide(nil)
        }
        application.activate(ignoringOtherApps: true)
        openSettingsWindow()
        focusSettingsWindow()
        scheduleAfterCurrentTurn { [weak self] in
            self?.focusSettingsWindow()
        }
    }

    private var settingsWindow: NSWindow? {
        application.windows.first {
            $0.identifier == Self.settingsWindowIdentifier
        }
    }

    private func focusSettingsWindow() {
        guard let window = settingsWindow else { return }
        if window.isMiniaturized {
            window.deminiaturize(nil)
        }
        if !window.isOnActiveSpace {
            var behavior = window.collectionBehavior
            behavior.remove(.canJoinAllSpaces)
            behavior.insert(.moveToActiveSpace)
            window.collectionBehavior = behavior
        }
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        application.activate(ignoringOtherApps: true)
    }
}

private final class SettingsOpenActionBox {
    var action: OpenSettingsAction?
}

private struct SettingsSceneBridge: View {
    let onResolve: (OpenSettingsAction) -> Void
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        let _ = onResolve(openSettings)
        Color.clear.frame(width: 1, height: 1)
    }
}
