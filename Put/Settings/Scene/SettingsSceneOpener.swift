import AppKit
import SwiftUI

/// Application-level state and actions needed to bring the Settings window forward.
protocol SettingsApplicationControlling: AnyObject {
	var isHidden: Bool { get }
	var isActive: Bool { get }
	var windows: [NSWindow] { get }
	func activate(ignoringOtherApps flag: Bool)
	func unhide(_ sender: Any?)
}

extension NSApplication: SettingsApplicationControlling {}

/// Resolves SwiftUI's Settings scene action for AppKit menu commands.
final class SettingsSceneOpener {
	private let application: any SettingsApplicationControlling
	private let openSettingsWindow: () -> Void
	private let scheduleAfterCurrentTurn:
		(@escaping @MainActor () -> Void) -> Void
	private let readiness: () -> Bool

	private var host: NSHostingView<SettingsSceneBridge>?
	private weak var settingsWindow: NSWindow?
	private weak var configuredWindow: NSWindow?
	private var pendingPresentation = false
	private var pendingSpaceRestoration: PendingSpaceRestoration?
	private var nextSpaceRestorationToken = 0

	var isReady: Bool {
		readiness()
	}

	init(
		application: any SettingsApplicationControlling = NSApplication.shared,
		openSettingsWindow: (() -> Void)? = nil,
		scheduleAfterCurrentTurn:
			@escaping (@escaping @MainActor () -> Void) -> Void = { work in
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
		restorePendingSpaceBehavior()
		openSettingsWindow()
		if application.isHidden {
			application.unhide(nil)
		}
		if let settingsWindow {
			present(settingsWindow)
		} else {
			pendingPresentation = true
		}
	}

	func attach(_ window: NSWindow) {
		if pendingSpaceRestoration?.window !== window {
			restorePendingSpaceBehavior()
		}
		settingsWindow = window
		configureIfNeeded(window)
		guard pendingPresentation else { return }
		pendingPresentation = false
		present(window)
	}

	func detach(_ window: NSWindow) {
		guard settingsWindow === window else { return }
		settingsWindow = nil
		if configuredWindow === window {
			configuredWindow = nil
		}
		restorePendingSpaceBehavior(for: window)
	}

	private func configureIfNeeded(_ window: NSWindow) {
		guard configuredWindow !== window else { return }
		configuredWindow = window
		ensureSettingsWindowConfiguration(window)
	}

	private func ensureSettingsWindowConfiguration(_ window: NSWindow) {
		guard window === settingsWindow else { return }
		if !window.styleMask.contains(.resizable) {
			window.styleMask.insert(.resizable)
		}
		if window.contentMinSize != SettingsWindowMetrics.minSize {
			window.contentMinSize = SettingsWindowMetrics.minSize
		}
	}

	private func present(_ window: NSWindow) {
		restorePendingSpaceBehavior()
		if application.isHidden {
			application.unhide(nil)
		}
		if window.isMiniaturized {
			window.deminiaturize(nil)
		}
		if window.level != .normal {
			window.level = .normal
		}
		if !window.isOnActiveSpace {
			moveTemporarilyToActiveSpace(window)
		}
		if !application.isActive {
			application.activate(ignoringOtherApps: true)
		}
		if !window.isKeyWindow {
			window.makeKeyAndOrderFront(nil)
		}
	}

	private func moveTemporarilyToActiveSpace(_ window: NSWindow) {
		nextSpaceRestorationToken += 1
		let token = nextSpaceRestorationToken
		let originalBehavior = window.collectionBehavior
		pendingSpaceRestoration = PendingSpaceRestoration(
			window: window,
			behavior: originalBehavior,
			token: token
		)
		var behavior = originalBehavior
		behavior.remove(.canJoinAllSpaces)
		behavior.insert(.moveToActiveSpace)
		window.collectionBehavior = behavior
		scheduleAfterCurrentTurn { [weak self] in
			self?.restorePendingSpaceBehavior(token: token)
		}
	}

	private func restorePendingSpaceBehavior(for window: NSWindow? = nil) {
		guard let pending = pendingSpaceRestoration else { return }
		if let window, pending.window !== window { return }
		pending.window?.collectionBehavior = pending.behavior
		pendingSpaceRestoration = nil
	}

	private func restorePendingSpaceBehavior(token: Int) {
		guard pendingSpaceRestoration?.token == token else { return }
		restorePendingSpaceBehavior()
	}
}

private final class PendingSpaceRestoration {
	weak var window: NSWindow?
	let behavior: NSWindow.CollectionBehavior
	let token: Int

	init(
		window: NSWindow,
		behavior: NSWindow.CollectionBehavior,
		token: Int
	) {
		self.window = window
		self.behavior = behavior
		self.token = token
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
