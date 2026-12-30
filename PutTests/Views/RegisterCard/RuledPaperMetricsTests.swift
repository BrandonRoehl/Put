import Foundation
import Testing

@testable import Put

struct RuledPaperMetricsTests {
    @Test func ruleSpacingMatchesTextLineHeight() {
        let positions = RuledPaperMetrics.linePositions(height: 160)
        #expect(positions.count > 2)
        for (lower, upper) in zip(positions, positions.dropFirst()) {
            #expect(upper - lower == RuledPaperMetrics.lineHeight)
        }
        #expect(RuledPaperMetrics.lineHeight == 15)
    }

    @Test func rulesStartSlightlyBelowFirstTextBaseline() {
        #expect(RuledPaperMetrics.firstBaselineY > RuledPaperMetrics.verticalPadding)
        #expect(
            RuledPaperMetrics.firstBaselineY
                < RuledPaperMetrics.verticalPadding + RuledPaperMetrics.lineHeight
        )
        #expect(
            RuledPaperMetrics.firstRuleY - RuledPaperMetrics.firstBaselineY
                == RuledPaperMetrics.baselineClearance
        )
        #expect(RuledPaperMetrics.baselineClearance > 0)
        #expect(RuledPaperMetrics.baselineClearance < 3)
    }

    @Test func rulesFillToBottomOfAvailableSpace() {
        for height in stride(from: 20.0, through: 220.0, by: 7.0) {
            let positions = RuledPaperMetrics.linePositions(height: height)
            #expect(positions.last ?? 0 >= height)
            #expect(positions.last ?? 0 < height + RuledPaperMetrics.lineHeight)
        }
    }

    @Test func previewTextUsesAllAvailableLines() {
        #expect(PreviewTextMetrics.lineHeight == 15)
        #expect(PreviewTextMetrics.maxLineCount(height: 176) == 11)
        #expect(PreviewTextMetrics.maxLineCount(height: 160) == 10)
        #expect(PreviewTextMetrics.maxLineCount(height: 95) == 5)
        #expect(PreviewTextMetrics.maxLineCount(height: 20) == 1)
    }
}
