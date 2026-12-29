import AppKit
import Carbon
import CoreGraphics
import SwiftUI
import Testing

@testable import Put

struct HotKeyAndTimeTests {
    @Test func defaultActivatePutIsShiftCommandV() {
        let binding = HotKeyBinding.activatePutDefault
        #expect(binding.keyCode == UInt32(kVK_ANSI_V))
        #expect(binding.modifiers == UInt32(cmdKey | shiftKey))
        #expect(binding.displayString == "⇧⌘V")
    }

    @Test func relativeCaptureTimeShowsJustNowForRecentCopies() {
        let now = CaptureTestSupport.baseTime
        #expect(RelativeCaptureTime.text(for: nil, relativeTo: now) == "")
        #expect(
            RelativeCaptureTime.text(for: now.addingTimeInterval(-5), relativeTo: now)
                == "Just now"
        )
        #expect(
            RelativeCaptureTime.text(for: now.addingTimeInterval(-59), relativeTo: now)
                == "Just now"
        )
        #expect(
            RelativeCaptureTime.text(for: now.addingTimeInterval(-120), relativeTo: now)
                != "Just now"
        )
    }
}
