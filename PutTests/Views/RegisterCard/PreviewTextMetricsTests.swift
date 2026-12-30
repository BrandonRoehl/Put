import Foundation
import Testing

@testable import Put

struct PreviewTextMetricsTests {
    @Test func previewTextUsesAllAvailableLines() {
        let lineHeight = PreviewTextMetrics.lineHeight(forFontSize: 12)
        #expect(lineHeight == 15)
        #expect(PreviewTextMetrics.maxLineCount(height: 176, lineHeight: lineHeight) == 11)
        #expect(PreviewTextMetrics.maxLineCount(height: 160, lineHeight: lineHeight) == 10)
        #expect(PreviewTextMetrics.maxLineCount(height: 95, lineHeight: lineHeight) == 5)
        #expect(PreviewTextMetrics.maxLineCount(height: 20, lineHeight: lineHeight) == 1)
    }

    @Test func metricsScaleWithFontSize() {
        let regular = PreviewTextMetrics.lineHeight(forFontSize: 12)
        let large = PreviewTextMetrics.lineHeight(forFontSize: 18)
        #expect(large > regular)
        #expect(
            PreviewTextMetrics.maxLineCount(height: 176, lineHeight: large)
                < PreviewTextMetrics.maxLineCount(height: 176, lineHeight: regular)
        )
    }
}
