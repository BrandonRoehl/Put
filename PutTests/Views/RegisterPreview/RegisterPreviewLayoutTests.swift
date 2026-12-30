import CoreGraphics
import Foundation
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

    @Test func cancelledPreviewImageDecodeReturnsNil() async {
        let task = Task {
            while !Task.isCancelled {
                await Task.yield()
            }
            return await RegisterCardPresentationBuilder.decodeImageAsync(
                Data([1, 2, 3]),
                maxPixelSize: 128
            )
        }
        task.cancel()
        #expect(await task.value == nil)
    }

    @Test func widthIsFixedAt640Points() {
        #expect(RegisterPreviewLayout.width == 640)
    }

    @Test func largerSystemTextSizeGrowsHeaderAndShrinksContentCap() {
        let header = RegisterPreviewLayout.headerHeight(forScale: 1.5)
        #expect(header == 96)
        #expect(
            RegisterPreviewLayout.headerHeight(forScale: 0.8)
                == RegisterPreviewLayout.headerHeight
        )
        let screenHeight: CGFloat = 900
        let height = RegisterPreviewLayout.clampedContentHeight(
            measured: 2000,
            screenHeight: screenHeight,
            headerHeight: header
        )
        #expect(height + header <= screenHeight * 0.7)
    }
}
