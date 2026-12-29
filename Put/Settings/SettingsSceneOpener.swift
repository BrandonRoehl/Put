import AppKit
import SwiftUI

/// Resolves SwiftUI's Settings scene action for AppKit menu commands.
final class SettingsSceneOpener {
    private var openSettingsAction: OpenSettingsAction?
    private var host: NSHostingView<SettingsSceneBridge>?

    var isReady: Bool {
        openSettingsAction != nil
    }

    init() {
        let host = NSHostingView(
            rootView: SettingsSceneBridge { [weak self] action in
                self?.openSettingsAction = action
            }
        )
        host.frame = NSRect(x: 0, y: 0, width: 1, height: 1)
        host.layoutSubtreeIfNeeded()
        self.host = host
    }

    func open() {
        NSApp.activate(ignoringOtherApps: true)
        openSettingsAction?()
    }
}

private struct SettingsSceneBridge: View {
    let onResolve: (OpenSettingsAction) -> Void
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        let _ = onResolve(openSettings)
        Color.clear.frame(width: 1, height: 1)
    }
}
