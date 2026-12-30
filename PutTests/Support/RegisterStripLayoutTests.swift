import CoreGraphics
import Testing

@testable import Put

struct RegisterStripLayoutTests {
    @Test func initialViewportIncludesOnlyIntersectingCards() {
        let range = RegisterStripViewport.visibleRange(
            contentOffsetX: 0,
            viewportWidth: 900,
            registerCount: 10
        )
        #expect(range == 0..<4)
    }

    @Test func scrolledViewportSkipsFullyHiddenCardsAndIncludesPeekingCard() {
        let range = RegisterStripViewport.visibleRange(
            contentOffsetX: 266,
            viewportWidth: 900,
            registerCount: 10
        )
        #expect(range == 1..<5)
    }

    @Test func partiallyVisibleCardsAreIncluded() {
        let range = RegisterStripViewport.visibleRange(
            contentOffsetX: 251,
            viewportWidth: 100,
            registerCount: 10
        )
        #expect(range == 0..<2)
    }

    @Test func rangeIsClampedToRegisterCountAndEmptyStatesAreEmpty() {
        #expect(
            RegisterStripViewport.visibleRange(
                contentOffsetX: 0,
                viewportWidth: 900,
                registerCount: 2
            ) == 0..<2
        )
        #expect(
            RegisterStripViewport.visibleRange(
                contentOffsetX: 0,
                viewportWidth: 900,
                registerCount: 0
            ) == 0..<0
        )
        #expect(
            RegisterStripViewport.visibleRange(
                contentOffsetX: 5000,
                viewportWidth: 900,
                registerCount: 3
            ) == 0..<0
        )
    }

    @Test func layoutMetricsMatchCardSizing() {
        #expect(OverlayLayout.registerCardWidth == 232)
        #expect(OverlayLayout.registerCardSpacing == 14)
        #expect(OverlayLayout.registerStripHorizontalPadding == 20)
        #expect(OverlayLayout.registerStripVerticalPadding == 12)
        #expect(OverlayLayout.registerCardHeight(forStripHeight: 300) == 276)
        #expect(OverlayLayout.registerCardHeight(forStripHeight: 100) == 150)
    }
}
