import AppKit
import SwiftUI

/// Geometry for the top-center toast just below the menu bar.
enum ToastLayout {
	static let topMargin: CGFloat = 10
	// Leave room for three pills and their glass shadows while the stack animates.
	static let size = CGSize(width: 440, height: 360)

	static func frame(
		forScreenFrame screenFrame: CGRect,
		visibleFrame: CGRect,
		size: CGSize = ToastLayout.size
	) -> CGRect {
		let x = screenFrame.midX - size.width / 2
		let y = visibleFrame.maxY - topMargin - size.height
		let clampedY = max(
			screenFrame.minY + topMargin,
			min(y, screenFrame.maxY - size.height)
		)
		return CGRect(x: x, y: clampedY, width: size.width, height: size.height)
	}
}

/// Owns the click-through, non-focusing Liquid Glass toast window.
final class ToastController: NSObject, ToastPresenting {
	private(set) var panel: ToastPanel?
	private let stack = ToastStack()
	private let screenSharingVisibility: ScreenSharingVisibilityController

	init(
		screenSharingVisibility: ScreenSharingVisibilityController =
			ScreenSharingVisibilityController()
	) {
		self.screenSharingVisibility = screenSharingVisibility
		super.init()
		stack.onEmpty = { [weak self] in
			self?.panel?.orderOut(nil)
		}
	}

	func show(_ spec: ToastSpec) {
		let panel = makePanelIfNeeded()
		let screen = ActiveScreen.containingMouse()
		let frame = ToastLayout.frame(
			forScreenFrame: screen.frame,
			visibleFrame: screen.visibleFrame
		)
		panel.setFrame(frame, display: false)
		stack.show(spec)
		panel.orderFrontRegardless()
		announce(spec, on: panel)
	}

	private func makePanelIfNeeded() -> ToastPanel {
		if let panel { return panel }
		let panel = ToastPanel(
			contentRect: .zero,
			styleMask: [.borderless, .nonactivatingPanel],
			backing: .buffered,
			defer: false
		)
		panel.isOpaque = false
		panel.backgroundColor = .clear
		panel.hasShadow = false
		panel.ignoresMouseEvents = true
		panel.isFloatingPanel = true
		panel.becomesKeyOnlyIfNeeded = true
		panel.level = .statusBar
		panel.collectionBehavior = [
			.canJoinAllSpaces, .fullScreenAuxiliary, .transient,
		]
		panel.hidesOnDeactivate = false
		panel.isMovable = false
		panel.isReleasedWhenClosed = false
		panel.animationBehavior = .none
		panel.contentView = NSHostingView(
			rootView: ToastStackView(stack: stack)
		)
		screenSharingVisibility.register(panel)
		self.panel = panel
		return panel
	}

	private func announce(_ spec: ToastSpec, on panel: ToastPanel) {
		NSAccessibility.post(
			element: panel,
			notification: .announcementRequested,
			userInfo: [
				.announcement: spec.accessibilityAnnouncement,
				.priority: NSAccessibilityPriorityLevel.high.rawValue,
			]
		)
	}
}

final class ToastPanel: CaptureVisibilityPanel {
	override var canBecomeKey: Bool { false }
	override var canBecomeMain: Bool { false }
}
