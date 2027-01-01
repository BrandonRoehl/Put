import CoreGraphics

/// Maps the horizontal strip's scroll viewport to the range of Register card
/// indices that intersect it. Card widths and spacing are fixed, so no layout
/// measurement is required.
nonisolated enum RegisterStripViewport {
    /// Fixed, predictable overscan of one adjacent card on each side.
    static let preparedOverscanCardCount = 1

    static func visibleRange(
        contentOffsetX: CGFloat,
        viewportWidth: CGFloat,
        registerCount: Int
    ) -> Range<Int> {
        guard registerCount > 0, viewportWidth > 0 else { return 0..<0 }
        let minX = contentOffsetX
        let maxX = contentOffsetX + viewportWidth
        let step = OverlayLayout.registerCardWidth + OverlayLayout.registerCardSpacing
        let padding = OverlayLayout.registerStripHorizontalPadding

        let firstCandidate =
            Int(floor((minX - padding - OverlayLayout.registerCardWidth) / step)) + 1
        let lastCandidate = Int(ceil((maxX - padding) / step)) - 1
        let start = max(0, firstCandidate)
        let end = min(registerCount - 1, lastCandidate)
        guard end >= start else { return 0..<0 }
        return start..<(end + 1)
    }

    /// Inset-aware bounds used when the Register list changes size.
    static func clampedContentOffset(
        _ offset: CGFloat,
        viewportWidth: CGFloat,
        registerCount: Int
    ) -> CGFloat {
        guard registerCount > 0 else { return 0 }
        let step = OverlayLayout.registerCardWidth + OverlayLayout.registerCardSpacing
        let contentWidth = CGFloat(registerCount) * step - OverlayLayout.registerCardSpacing
            + 2 * OverlayLayout.registerStripHorizontalPadding
        return min(max(0, offset), max(0, contentWidth - viewportWidth))
    }

    /// Moves the viewport only far enough to reveal the card with its edge padding.
    static func offsetRevealingCard(
        at index: Int,
        contentOffsetX: CGFloat,
        viewportWidth: CGFloat
    ) -> CGFloat {
        let cardWidth = OverlayLayout.registerCardWidth
        let padding = OverlayLayout.registerStripHorizontalPadding
        let leadingOffset = CGFloat(index) * (cardWidth + OverlayLayout.registerCardSpacing)
        let trailingOffset = leadingOffset + cardWidth + 2 * padding - viewportWidth
        return min(max(contentOffsetX, trailingOffset, 0), leadingOffset)
    }

    /// Expands the visible Register indices by bounded adjacent overscan and
    /// clamps the result to the active list. Empty visible or input ranges stay
    /// empty.
    static func preparedRange(
        for visibleRange: Range<Int>,
        registerCount: Int,
        overscanCardCount: Int = preparedOverscanCardCount
    ) -> Range<Int> {
        guard registerCount > 0, !visibleRange.isEmpty else { return 0..<0 }
        let lower = min(max(visibleRange.lowerBound, 0), registerCount)
        let upper = min(max(visibleRange.upperBound, lower), registerCount)
        guard lower < upper else { return 0..<0 }
        let overscan = max(0, overscanCardCount)
        let preparedLower = max(0, lower - overscan)
        let preparedUpper = min(registerCount, upper + overscan)
        return preparedLower..<preparedUpper
    }
}
