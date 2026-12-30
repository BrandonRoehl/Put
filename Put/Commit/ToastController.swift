import AppKit
import QuartzCore
import SwiftUI

/// Geometry for the top-center toast just below the menu bar.
enum ToastLayout {
    static let topMargin: CGFloat = 10
    static let maxWidth: CGFloat = 360
    static let horizontalPadding: CGFloat = 20
    static let verticalPadding: CGFloat = 14
    static let contentSpacing: CGFloat = 7
    static let keycapHorizontalPadding: CGFloat = 9
    static let keycapVerticalPadding: CGFloat = 3

    private static let messageFont = NSFont.systemFont(ofSize: 14, weight: .semibold)
    private static let keycapFont: NSFont = {
        let base = NSFont.systemFont(ofSize: 12, weight: .semibold)
        guard let descriptor = base.fontDescriptor.withDesign(.rounded),
            let rounded = NSFont(descriptor: descriptor, size: 12)
        else {
            return base
        }
        return rounded
    }()

    static func frame(
        forScreenFrame screenFrame: CGRect,
        visibleFrame: CGRect,
        size: CGSize
    ) -> CGRect {
        let x = screenFrame.midX - size.width / 2
        let y = visibleFrame.maxY - topMargin - size.height
        let clampedY = max(screenFrame.minY + topMargin, min(y, screenFrame.maxY - size.height))
        return CGRect(x: x, y: clampedY, width: size.width, height: size.height)
    }

    /// Hugs the message and optional keycap, wrapping long messages at `maxWidth`.
    static func size(for spec: ToastSpec) -> CGSize {
        let maxTextWidth = maxWidth - 2 * horizontalPadding
        let messageSize = measuredTextSize(
            spec.message,
            font: messageFont,
            constrainedToWidth: maxTextWidth
        )
        var contentWidth = min(messageSize.width, maxTextWidth)
        var contentHeight = messageSize.height
        if let keycap = spec.keycap {
            let keycapText = measuredTextSize(
                keycap,
                font: keycapFont,
                constrainedToWidth: maxTextWidth
            )
            let boxWidth = keycapText.width + 2 * keycapHorizontalPadding
            let boxHeight = keycapText.height + 2 * keycapVerticalPadding
            contentWidth = max(contentWidth, boxWidth)
            contentHeight += contentSpacing + boxHeight
        }
        return CGSize(
            width: ceil(min(maxWidth, contentWidth + 2 * horizontalPadding)),
            height: ceil(contentHeight + 2 * verticalPadding)
        )
    }

    private static func measuredTextSize(
        _ text: String,
        font: NSFont,
        constrainedToWidth width: CGFloat
    ) -> CGSize {
        let rect = (text as NSString).boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font]
        )
        return CGSize(width: ceil(rect.width), height: ceil(rect.height))
    }
}

/// Owns the click-through, non-focusing Liquid Glass toast window.
final class ToastController: NSObject, ToastPresenting {
    private(set) var panel: ToastPanel?
    private var dismissTask: Task<Void, Never>?
    private let screenSharingVisibility: ScreenSharingVisibilityController

    init(
        screenSharingVisibility: ScreenSharingVisibilityController =
            ScreenSharingVisibilityController()
    ) {
        self.screenSharingVisibility = screenSharingVisibility
        super.init()
    }

    func show(_ spec: ToastSpec) {
        dismissTask?.cancel()
        let panel = makePanelIfNeeded()
        present(panel, spec: spec)
        dismissTask = Task { [weak self, weak panel] in
            guard let self, let panel else { return }
            await self.holdAndDismiss(panel: panel, spec: spec)
        }
    }

    private func present(_ panel: ToastPanel, spec: ToastSpec) {
        let screen = ActiveScreen.containingMouse()
        let size = ToastLayout.size(for: spec)
        let frame = ToastLayout.frame(
            forScreenFrame: screen.frame,
            visibleFrame: screen.visibleFrame,
            size: size
        )
        panel.setFrame(frame, display: false)
        panel.contentView = NSHostingView(rootView: ToastView(spec: spec))
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        animateAlpha(of: panel, to: 1, duration: spec.fadeIn, timing: .easeOut)
        announce(spec, on: panel)
    }

    private func holdAndDismiss(panel: ToastPanel, spec: ToastSpec) async {
        do {
            try await Task.sleep(for: .seconds(spec.hold))
        } catch {
            return
        }
        guard !Task.isCancelled else { return }
        animateAlpha(of: panel, to: 0, duration: spec.fadeOut, timing: .easeIn)
        do {
            try await Task.sleep(for: .seconds(spec.fadeOut))
        } catch {
            return
        }
        guard !Task.isCancelled else { return }
        panel.orderOut(nil)
    }

    private func animateAlpha(
        of panel: ToastPanel,
        to alpha: CGFloat,
        duration: Double,
        timing: CAMediaTimingFunctionName
    ) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: timing)
            panel.animator().alphaValue = alpha
        }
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
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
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
