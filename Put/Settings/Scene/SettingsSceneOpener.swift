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
    /// SwiftUI's private Settings scene window identifier, verified on macOS 27.3.
    static let swiftUISettingsSceneWindowIdentifier = NSUserInterfaceItemIdentifier(
        "com_apple_SwiftUI_Settings_window"
    )

    private let application: any SettingsApplicationControlling
    private let openSettingsWindow: () -> Void
    private let scheduleAfterCurrentTurn: (@escaping @MainActor () -> Void) -> Void
    private let readiness: () -> Bool

    private var host: NSHostingView<SettingsSceneBridge>?
    private var pendingCollectionBehaviorRestoration:
        (
            window: NSWindow, behavior: NSWindow.CollectionBehavior
        )?

    var isReady: Bool {
        readiness()
    }

    init(
        application: any SettingsApplicationControlling = NSApplication.shared,
        openSettingsWindow: (() -> Void)? = nil,
        scheduleAfterCurrentTurn: @escaping (@escaping @MainActor () -> Void) -> Void = { work in
            DispatchQueue.main.async {
                work()
            }
        }
    ) {
        let host: NSHostingView<SettingsSceneBridge>?
        let openWindow: () -> Void
        let readiness: () -> Bool
        if let openSettingsWindow {
            host = nil
            openWindow = openSettingsWindow
            readiness = { true }
        } else {
            let actionBox = SettingsOpenActionBox()
            let hostingView = NSHostingView(
                rootView: SettingsSceneBridge { actionBox.action = $0 }
            )
            hostingView.frame = NSRect(x: 0, y: 0, width: 1, height: 1)
            hostingView.layoutSubtreeIfNeeded()
            host = hostingView
            openWindow = { actionBox.action?() }
            readiness = { actionBox.action != nil }
        }
        self.host = host
        self.application = application
        self.openSettingsWindow = openWindow
        self.scheduleAfterCurrentTurn = scheduleAfterCurrentTurn
        self.readiness = readiness
    }

    func open() {
        restorePendingCollectionBehavior()
        if application.isHidden {
            application.unhide(nil)
        }
        application.activate(ignoringOtherApps: true)
        openSettingsWindow()
        focusSettingsWindow()
        scheduleAfterCurrentTurn { [weak self] in
            self?.focusSettingsWindow()
            self?.restorePendingCollectionBehavior()
        }
    }

    private var settingsWindow: NSWindow? {
        application.windows.first {
            $0.identifier == Self.swiftUISettingsSceneWindowIdentifier
        }
    }

    private func focusSettingsWindow() {
        guard let window = settingsWindow else { return }
        if window.isMiniaturized {
            window.deminiaturize(nil)
        }
        window.level = .normal
        if !window.isOnActiveSpace {
            if pendingCollectionBehaviorRestoration?.window !== window {
                pendingCollectionBehaviorRestoration = (window, window.collectionBehavior)
            }
            var behavior = window.collectionBehavior
            behavior.remove(.canJoinAllSpaces)
            behavior.insert(.moveToActiveSpace)
            window.collectionBehavior = behavior
        }
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        application.activate(ignoringOtherApps: true)
    }

    private func restorePendingCollectionBehavior() {
        guard let pending = pendingCollectionBehaviorRestoration else { return }
        pending.window.collectionBehavior = pending.behavior
        pendingCollectionBehaviorRestoration = nil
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
