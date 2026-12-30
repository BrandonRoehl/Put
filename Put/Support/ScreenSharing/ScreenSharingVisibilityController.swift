import AppKit

/// Shared rule mapping the screen-sharing visibility preference to a window's capture visibility.
enum ScreenSharingCaptureRule {
    static func sharingType(visibleInCapture: Bool) -> NSWindow.SharingType {
        visibleInCapture ? .readOnly : .none
    }
}

/// Panel base that keeps the requested sharing type readable after AppKit restores capture.
/// On macOS 27, setting `sharingType` back from `.none` to `.readOnly` updates the window
/// server but the inherited getter keeps reporting `.none`.
class CaptureVisibilityPanel: NSPanel {
    private var requestedSharingType: NSWindow.SharingType = .readOnly

    override var sharingType: NSWindow.SharingType {
        get { requestedSharingType }
        set {
            requestedSharingType = newValue
            super.sharingType = newValue
        }
    }
}

/// Applies the shared capture-visibility rule to overlay and toast windows, existing and new.
final class ScreenSharingVisibilityController {
    var isVisibleInCapture: Bool {
        didSet {
            guard isVisibleInCapture != oldValue else { return }
            applyToRegisteredWindows()
        }
    }

    private var windows: [WeakWindow] = []

    init(
        isVisibleInCapture: Bool = GeneralSettingDefaults.showPutDuringScreenSharing
    ) {
        self.isVisibleInCapture = isVisibleInCapture
    }

    func register(_ window: NSWindow) {
        pruneReleasedWindows()
        windows.append(WeakWindow(window: window))
        apply(to: window)
    }

    func apply(to window: NSWindow) {
        window.sharingType = ScreenSharingCaptureRule.sharingType(
            visibleInCapture: isVisibleInCapture
        )
    }

    private func applyToRegisteredWindows() {
        pruneReleasedWindows()
        for entry in windows {
            guard let window = entry.window else { continue }
            apply(to: window)
        }
    }

    private func pruneReleasedWindows() {
        windows.removeAll { $0.window == nil }
    }
}

private final class WeakWindow {
    weak var window: NSWindow?

    init(window: NSWindow) {
        self.window = window
    }
}
