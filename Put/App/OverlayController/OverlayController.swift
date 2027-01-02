import AppKit
import Carbon
import QuartzCore
import SwiftUI

/// Owns the RegisterBin overlay panel, placement, keyboard handling, and commit flow.
final class OverlayController: NSObject {
	static let mouseDownEventMask: NSEvent.EventTypeMask = [
		.leftMouseDown, .rightMouseDown, .otherMouseDown,
	]
	static let continuationLocationTolerance: CGFloat = 6
	static let minimumPendingDismissalLifetime: TimeInterval = 0.5
	static let quickPasteKeyCodes: [UInt16: Int] = [
		UInt16(kVK_ANSI_1): 1,
		UInt16(kVK_ANSI_2): 2,
		UInt16(kVK_ANSI_3): 3,
		UInt16(kVK_ANSI_4): 4,
		UInt16(kVK_ANSI_5): 5,
		UInt16(kVK_ANSI_6): 6,
		UInt16(kVK_ANSI_7): 7,
		UInt16(kVK_ANSI_8): 8,
		UInt16(kVK_ANSI_9): 9,
	]

	let store: OverlayStore
	let menuController: AppMenuController
	let directPaste: DirectPasteCoordinator
	let accessController: PasteboardAccessController?
	let screenSharingVisibility: ScreenSharingVisibilityController
	let overlayHotKeyRegistrar: (any HotKeyRegistering)?
	var menuTrackingDepth = 0
	var quickPasteHotKeys: QuickPasteHotKeyManager?
	var plainTextModifier: PlainTextModifier {
		didSet {
			store.plainTextModifier = plainTextModifier
			store.updateModifierFlags(modifierFlagsProvider())
		}
	}
	var quickPasteModifier: PlainTextModifier {
		didSet {
			store.quickPasteModifier = quickPasteModifier
			store.updateModifierFlags(modifierFlagsProvider())
			refreshOverlayHotKeys()
		}
	}
	var modifierFlagsProvider: () -> NSEvent.ModifierFlags
	let modifierPoller: ModifierFlagsPoller
	let now: () -> TimeInterval
	var panel: OverlayPanel?
	var globalMouseMonitor: Any?
	var localKeyMonitor: Any?
	var outsideGestureGlobalMonitor: Any?
	var outsideGestureLocalMonitor: Any?
	var pendingOutsideDismissal: OverlayMouseDown?
	let frontmostTarget: () -> PreviousAppTarget?
	var pendingCommitTask: Task<Void, Never>?

	init(
		store: OverlayStore,
		menuController: AppMenuController,
		commitExecutor: CommitExecutor,
		directPaste: DirectPasteCoordinator? = nil,
		accessController: PasteboardAccessController? = nil,
		screenSharingVisibility: ScreenSharingVisibilityController =
			ScreenSharingVisibilityController(),
		plainTextModifier: PlainTextModifier = .shift,
		quickPasteModifier: PlainTextModifier = .command,
		modifierFlagsProvider: @escaping () -> NSEvent.ModifierFlags = {
			NSEvent.modifierFlags
		},
		quickPasteRegistrar: (any HotKeyRegistering)? = nil,
		now: @escaping () -> TimeInterval = {
			ProcessInfo.processInfo.systemUptime
		},
		modifierPoller: ModifierFlagsPoller? = nil,
		frontmostTarget: @escaping () -> PreviousAppTarget? = {
			guard let app = NSWorkspace.shared.frontmostApplication,
				app.processIdentifier
					!= ProcessInfo.processInfo.processIdentifier,
				app.activationPolicy == .regular, !app.isTerminated
			else { return nil }
			return PreviousAppTarget(RunningApplicationPreviousApp(app))
		}
	) {
		self.overlayHotKeyRegistrar = quickPasteRegistrar
		self.store = store
		self.menuController = menuController
		self.directPaste =
			directPaste
			?? DirectPasteCoordinator.clipboardOnly(executor: commitExecutor)
		self.accessController = accessController
		self.screenSharingVisibility = screenSharingVisibility
		self.plainTextModifier = plainTextModifier
		self.quickPasteModifier = quickPasteModifier
		self.modifierFlagsProvider = modifierFlagsProvider
		self.modifierPoller = modifierPoller ?? ModifierFlagsPoller()
		self.now = now
		self.frontmostTarget = frontmostTarget
		super.init()
		store.plainTextModifier = plainTextModifier
		store.quickPasteModifier = quickPasteModifier
		if let quickPasteRegistrar {
			quickPasteHotKeys = QuickPasteHotKeyManager(
				registrar: quickPasteRegistrar
			) { [weak self] slot in
				self?.handleQuickPaste(slot: slot)
			}
		}
	}

	var isOpen: Bool {
		panel?.isVisible == true
	}
}
