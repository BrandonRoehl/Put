import Observation

/// Presentation state for the Putboard overlay.
@MainActor
@Observable
final class OverlayStore {
    private(set) var isPresented = false

    func markPresented() {
        isPresented = true
    }

    func markDismissed() {
        isPresented = false
    }
}
