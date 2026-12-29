import AppKit
import Foundation

struct OverlayMouseDown: Equatable, Sendable {
    let timestamp: TimeInterval
    let location: CGPoint

    init(timestamp: TimeInterval, location: CGPoint) {
        self.timestamp = timestamp
        self.location = location
    }

    init(_ event: NSEvent) {
        self.timestamp = event.timestamp
        if let window = event.window {
            self.location = window.convertPoint(toScreen: event.locationInWindow)
        } else {
            self.location = event.locationInWindow
        }
    }
}
