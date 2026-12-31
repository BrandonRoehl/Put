import AppKit
import Foundation

extension OverlayController {
    /// Only the global monitor dismisses an open overlay. Local follow-up
    /// events track the same gesture after dismissal to avoid reopening Put.
    func handleOutsideMouseDown(_ mouseDown: OverlayMouseDown) {
        if isOpen {
            guard !store.isAuthenticatingRegisterBin else { return }
            hidePanel()
            pendingOutsideDismissal = mouseDown
            installOutsideGestureMonitors()
            return
        }
        guard let pendingOutsideDismissal else { return }
        if isContinuation(of: pendingOutsideDismissal, mouseDown) {
            self.pendingOutsideDismissal = mouseDown
        } else {
            clearOutsideInteraction()
        }
    }

    func consumePendingOutsideDismissal() -> Bool {
        guard let pendingOutsideDismissal else { return false }
        let lifetime = max(
            NSEvent.doubleClickInterval,
            Self.minimumPendingDismissalLifetime
        )
        guard now() - pendingOutsideDismissal.timestamp <= lifetime else {
            clearOutsideInteraction()
            return false
        }
        clearOutsideInteraction()
        return true
    }

    private func isContinuation(
        of previous: OverlayMouseDown,
        _ next: OverlayMouseDown
    ) -> Bool {
        guard next.timestamp >= previous.timestamp,
            next.timestamp - previous.timestamp <= NSEvent.doubleClickInterval
        else {
            return false
        }
        let distance = hypot(
            next.location.x - previous.location.x,
            next.location.y - previous.location.y
        )
        return distance <= Self.continuationLocationTolerance
    }

    func installOutsideGestureMonitors() {
        removeOutsideGestureMonitors()
        outsideGestureGlobalMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: Self.mouseDownEventMask
        ) { [weak self] event in
            let mouseDown = OverlayMouseDown(event)
            Self.onMainThread { [weak self] in
                self?.handleOutsideMouseDown(mouseDown)
            }
        }
        outsideGestureLocalMonitor = NSEvent.addLocalMonitorForEvents(
            matching: Self.mouseDownEventMask
        ) { [weak self] event in
            self?.handleOutsideMouseDown(OverlayMouseDown(event))
            return event
        }
    }

    func removeOutsideGestureMonitors() {
        if let outsideGestureGlobalMonitor {
            NSEvent.removeMonitor(outsideGestureGlobalMonitor)
            self.outsideGestureGlobalMonitor = nil
        }
        if let outsideGestureLocalMonitor {
            NSEvent.removeMonitor(outsideGestureLocalMonitor)
            self.outsideGestureLocalMonitor = nil
        }
    }

    func clearOutsideInteraction() {
        pendingOutsideDismissal = nil
        removeOutsideGestureMonitors()
    }

    nonisolated static func onMainThread(_ body: @escaping @MainActor () -> Void) {
        if Thread.isMainThread {
            MainActor.assumeIsolated(body)
        } else {
            Task { @MainActor in
                body()
            }
        }
    }
}
