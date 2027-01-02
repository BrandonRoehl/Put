import AppKit
import QuartzCore
import SwiftUI

extension OverlayController {
	func present(preferClipboardHistory: Bool = false) {
		directPaste.cancelPendingCommit()
		clearOutsideInteraction()
		accessController?.refresh()
		store.markPresented(preferClipboardHistory: preferClipboardHistory)
		store.updateModifierFlags(modifierFlagsProvider())

		let screen = ActiveScreen.containingMouse()
		let targetFrame = OverlayLayout.frame(forScreenFrame: screen.frame)
		let panel = panel ?? makePanel()
		self.panel = panel

		let reduceMotion = NSWorkspace.shared
			.accessibilityDisplayShouldReduceMotion
		let startFrame =
			reduceMotion
			? targetFrame
			: targetFrame.offsetBy(dx: 0, dy: -OverlayLayout.slideDistance)
		panel.setFrame(startFrame, display: false)
		panel.alphaValue = 0
		panel.makeKeyAndOrderFront(nil)
		refreshOverlayHotKeys()

		NSAnimationContext.runAnimationGroup { context in
			context.duration = 0.18
			context.timingFunction = CAMediaTimingFunction(name: .easeOut)
			panel.animator().alphaValue = 1
			if !reduceMotion {
				panel.animator().setFrame(targetFrame, display: true)
			}
		}
		installDismissMonitors()
		startModifierPolling()
	}

	func dismiss() {
		clearOutsideInteraction()
		hidePanel()
	}

	func hidePanel() {
		directPaste.cancelPendingCommit()
		hidePanelContent()
	}

	private func hidePanelContent() {
		stopModifierPolling()
		overlayHotKeyRegistrar?.unregister(id: GlobalHotKeyID.dismissOverlay)
		quickPasteHotKeys?.overlayDidClose()
		removeDismissMonitors()
		panel?.orderOut(nil)
		store.markDismissed()
	}

	func completeCommitDismissal() {
		clearOutsideInteraction()
		hidePanelContent()
	}

	private func makePanel() -> OverlayPanel {
		let panel = OverlayPanel.makeOverlayPanel()
		screenSharingVisibility.register(panel)
		panel.onEscape = { [weak self] in self?.handleEscape() }
		panel.contentView = NSHostingView(
			rootView: OverlayRootView(
				store: store,
				accessController: accessController,
				onShowMenu: { [weak self] in
					guard let self else { return }
					self.menuController.popUp(
						atScreenPoint: NSEvent.mouseLocation
					)
				}
			)
		)
		return panel
	}
}
