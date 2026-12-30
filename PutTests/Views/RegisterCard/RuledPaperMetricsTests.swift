import Foundation
import Testing

@testable import Put

struct RuledPaperMetricsTests {
    @Test func ruleSpacingMatchesTextLineHeight() {
        let metrics = RuledPaperMetrics(fontSize: 12)
        let positions = metrics.linePositions(height: 160)
        #expect(positions.count > 2)
        for (lower, upper) in zip(positions, positions.dropFirst()) {
            #expect(upper - lower == metrics.lineHeight)
        }
        #expect(metrics.lineHeight == 15)
    }

    @Test func rulesStartSlightlyBelowFirstTextBaseline() {
        let metrics = RuledPaperMetrics(fontSize: 12)
        #expect(metrics.firstBaselineY > RuledPaperMetrics.verticalPadding)
        #expect(
            metrics.firstBaselineY
                < RuledPaperMetrics.verticalPadding + metrics.lineHeight
        )
        #expect(metrics.firstRuleY - metrics.firstBaselineY == RuledPaperMetrics.baselineClearance)
        #expect(RuledPaperMetrics.baselineClearance > 0)
        #expect(RuledPaperMetrics.baselineClearance < 3)
    }

    @Test func rulesFillToBottomOfAvailableSpace() {
        for height in stride(from: 20.0, through: 220.0, by: 7.0) {
            let metrics = RuledPaperMetrics(fontSize: 12)
            let positions = metrics.linePositions(height: height)
            #expect(positions.last ?? 0 >= height)
            #expect(positions.last ?? 0 < height + metrics.lineHeight)
        }
    }

    @Test func previewTextUsesAllAvailableLines() {
        let lineHeight = PreviewTextMetrics.lineHeight(forFontSize: 12)
        #expect(lineHeight == 15)
        #expect(PreviewTextMetrics.maxLineCount(height: 176, lineHeight: lineHeight) == 11)
        #expect(PreviewTextMetrics.maxLineCount(height: 160, lineHeight: lineHeight) == 10)
        #expect(PreviewTextMetrics.maxLineCount(height: 95, lineHeight: lineHeight) == 5)
        #expect(PreviewTextMetrics.maxLineCount(height: 20, lineHeight: lineHeight) == 1)
    }

    @Test func metricsScaleWithFontSize() {
        let regular = RuledPaperMetrics(fontSize: 12)
        let large = RuledPaperMetrics(fontSize: 18)
        #expect(large.lineHeight > regular.lineHeight)
        #expect(large.firstRuleY > regular.firstRuleY)
        #expect(
            PreviewTextMetrics.maxLineCount(height: 176, lineHeight: large.lineHeight)
                < PreviewTextMetrics.maxLineCount(height: 176, lineHeight: regular.lineHeight)
        )
        let positions = large.linePositions(height: 176)
        for (lower, upper) in zip(positions, positions.dropFirst()) {
            #expect(upper - lower == large.lineHeight)
        }
    }
}
