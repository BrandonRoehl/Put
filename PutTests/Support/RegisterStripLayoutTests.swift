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

    @Test func focusScrollPreservesBothInsetsWithMinimalMovement() {
        // With a 500-point viewport, the second card fits within the inset
        // at offsets 18 through 246.
        for (index, offset, expected) in [
            (0, CGFloat(20), CGFloat(0)),
            (1, 0, 18),
            (1, 100, 100),
            (1, 260, 246),
            (2, 18, 264)
        ] {
            #expect(
                RegisterStripViewport.offsetRevealingCard(
                    at: index,
                    contentOffsetX: offset,
                    viewportWidth: 500
                ) == expected
            )
        }
    }

    @Test func layoutMetricsMatchCardSizing() {
        #expect(OverlayLayout.registerCardWidth == 232)
        #expect(OverlayLayout.registerCardSpacing == 14)
        #expect(OverlayLayout.registerStripHorizontalPadding == 20)
        #expect(OverlayLayout.registerStripVerticalPadding == 12)
        #expect(OverlayLayout.registerCardHeight(forStripHeight: 300) == 276)
        #expect(OverlayLayout.registerCardHeight(forStripHeight: 100) == 150)
    }

    @Test func preparedRangeAddsOneFixedCardOfOverscanEachSide() {
        #expect(RegisterStripViewport.preparedOverscanCardCount == 1)
        #expect(
            RegisterStripViewport.preparedRange(
                for: 2..<5,
                registerCount: 10
            ) == 1..<6
        )
    }

    @Test func preparedRangeClampsAtBothEndsAndSmallResultSets() {
        #expect(
            RegisterStripViewport.preparedRange(
                for: 0..<2,
                registerCount: 5
            ) == 0..<3
        )
        #expect(
            RegisterStripViewport.preparedRange(
                for: 3..<5,
                registerCount: 5
            ) == 2..<5
        )
        #expect(
            RegisterStripViewport.preparedRange(
                for: 0..<1,
                registerCount: 1
            ) == 0..<1
        )
        #expect(
            RegisterStripViewport.preparedRange(
                for: 0..<1,
                registerCount: 2
            ) == 0..<2
        )
        #expect(
            RegisterStripViewport.preparedRange(
                for: 1..<2,
                registerCount: 2
            ) == 0..<2
        )
        #expect(
            RegisterStripViewport.preparedRange(
                for: 0..<3,
                registerCount: 3
            ) == 0..<3
        )
    }

    @Test func preparedRangeIsEmptyForEmptyInputOrVisibleRange() {
        #expect(
            RegisterStripViewport.preparedRange(
                for: 0..<0,
                registerCount: 0
            ) == 0..<0
        )
        #expect(
            RegisterStripViewport.preparedRange(
                for: 0..<0,
                registerCount: 10
            ) == 0..<0
        )
        #expect(
            RegisterStripViewport.preparedRange(
                for: 5..<8,
                registerCount: 3
            ) == 0..<0
        )
    }

    @Test func preparedRangeExpandsPartialCardsAndLargeScrollOffsets() {
        let partial = RegisterStripViewport.visibleRange(
            contentOffsetX: 266,
            viewportWidth: 900,
            registerCount: 10
        )
        #expect(partial == 1..<5)
        #expect(
            RegisterStripViewport.preparedRange(
                for: partial,
                registerCount: 10
            ) == 0..<6
        )

        let farScrolled = RegisterStripViewport.visibleRange(
            contentOffsetX: 20 + 246 * 500,
            viewportWidth: 900,
            registerCount: 1_000
        )
        #expect(farScrolled == 500..<504)
        #expect(
            RegisterStripViewport.preparedRange(
                for: farScrolled,
                registerCount: 1_000
            ) == 499..<505
        )
    }
}
