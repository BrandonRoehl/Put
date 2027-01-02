import AppKit
import Foundation

/// Coordinates Direct Paste planning, Accessibility prompting, activation waits, and fallback.
final class DirectPasteCoordinator {
	let isSupported: Bool
	let commitExecutor: CommitExecutor
	let commitPlanner: any CommitPlanning
	let store: (any PutStore)?
	let imageExporter: (any ImageFileExporting)?
	private let accessibility: any AccessibilityTrustProviding
	let pasteKeystroke: any PasteKeystrokePosting
	let activationWaiter: any DirectPasteActivationWaiting
	private let openSettingsHandler: () -> Void
	private var fallbackEnabled = DirectPasteSettings.defaultEnabled
	private var didRequestAccessibilityPrompt = false
	var actionGeneration = 0
	var actionTask: Task<Void, Never>?

	init(
		commitExecutor: CommitExecutor,
		commitPlanner: (any CommitPlanning)? = nil,
		store: (any PutStore)? = nil,
		imageExporter: (any ImageFileExporting)? = nil,
		isSupported: Bool? = nil,
		accessibility: (any AccessibilityTrustProviding)? = nil,
		pasteKeystroke: (any PasteKeystrokePosting)? = nil,
		activationWaiter: (any DirectPasteActivationWaiting)? = nil,
		clock: (any ClipboardClock)? = nil,
		openSystemSettings: (() -> Void)? = nil
	) {
		self.commitExecutor = commitExecutor
		self.commitPlanner = commitPlanner ?? CommitPlanner()
		self.store = store
		self.imageExporter = imageExporter
		self.isSupported = isSupported ?? DirectPasteSupport.isSupported
		self.accessibility = accessibility ?? SystemAccessibilityTrustProvider()
		self.pasteKeystroke = pasteKeystroke ?? SystemPasteKeystrokePoster()
		self.activationWaiter =
			activationWaiter
			?? DirectPasteActivationWaiter(
				clock: clock ?? SystemClipboardClock()
			)
		self.openSettingsHandler =
			openSystemSettings ?? {
				NSWorkspace.shared.open(
					DirectPasteSettings.accessibilitySettingsURL
				)
			}
	}

	/// Copy-only coordinator used when no Direct Paste wiring was supplied.
	static func clipboardOnly(executor: CommitExecutor)
		-> DirectPasteCoordinator
	{
		DirectPasteCoordinator(
			commitExecutor: executor,
			isSupported: false,
			accessibility: DisabledAccessibilityTrustProvider(),
			pasteKeystroke: DisabledPasteKeystrokePoster()
		)
	}

	/// Settings/status snapshot for the General tab (#10). Never prompts and skips checks when off.
	func status() -> DirectPasteStatus {
		guard isSupported else { return .unsupported }
		guard currentEnabled() else {
			return DirectPasteStatus(
				isSupported: true,
				isEnabled: false,
				isAccessibilityGranted: false
			)
		}
		return DirectPasteStatus(
			isSupported: true,
			isEnabled: true,
			isAccessibilityGranted: accessibility.isTrusted()
		)
	}

	func settings() -> DirectPasteSettings {
		DirectPasteSettings(status: status())
	}

	/// Persists the device-local toggle; turning ON immediately requests Accessibility.
	func setEnabled(_ enabled: Bool) throws {
		guard isSupported else { return }
		try persistEnabled(enabled)
		if enabled {
			didRequestAccessibilityPrompt = true
			_ = accessibility.requestPrompt()
		}
	}

	/// Hook for the General tab's Open System Settings button (#10).
	func openSystemSettings() {
		guard isSupported else { return }
		openSettingsHandler()
	}

	func cancelPendingCommit() {
		actionGeneration &+= 1
		actionTask?.cancel()
		actionTask = nil
	}

	func currentAvailability(allowingPrompt: Bool)
		-> DirectPasteAvailability
	{
		guard isSupported else { return .unavailable }
		guard currentEnabled() else {
			return DirectPasteAvailability(
				isSupported: true,
				isEnabled: false,
				isAccessibilityGranted: false
			)
		}
		var granted = accessibility.isTrusted()
		if !granted, allowingPrompt, !didRequestAccessibilityPrompt {
			didRequestAccessibilityPrompt = true
			granted = accessibility.requestPrompt()
		}
		return DirectPasteAvailability(
			isSupported: true,
			isEnabled: true,
			isAccessibilityGranted: granted
		)
	}

	private func currentEnabled() -> Bool {
		guard let store else { return fallbackEnabled }
		return (try? store.directPasteEnabled())
			?? DirectPasteSettings.defaultEnabled
	}

	private func persistEnabled(_ enabled: Bool) throws {
		if let store {
			try store.setDirectPasteEnabled(enabled)
		} else {
			fallbackEnabled = enabled
		}
	}
}
