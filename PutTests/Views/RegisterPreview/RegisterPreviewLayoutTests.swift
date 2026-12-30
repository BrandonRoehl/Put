import CoreGraphics
import Testing

@testable import Put

struct RegisterPreviewLayoutTests {
    @Test func contentHeightUsesMinimumForShortContent() {
        let height = RegisterPreviewLayout.clampedContentHeight(
            measured: 10,
            screenHeight: 900
        )
        #expect(height == RegisterPreviewLayout.minimumContentHeight)
    }

    @Test func contentHeightCapsAtSeventyPercentOfScreen() {
        let screenHeight: CGFloat = 900
        let height = RegisterPreviewLayout.clampedContentHeight(
            measured: 2000,
            screenHeight: screenHeight
        )
        #expect(height + RegisterPreviewLayout.headerHeight <= screenHeight * 0.7)
        #expect(
            height == RegisterPreviewLayout.maxContentHeight(screenHeight: screenHeight)
        )
    }
}
