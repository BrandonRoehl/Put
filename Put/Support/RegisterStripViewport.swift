import CoreGraphics

/// Maps the horizontal strip's scroll viewport to the range of Register card
/// indices that intersect it. Card widths and spacing are fixed, so no layout
/// measurement is required.
nonisolated enum RegisterStripViewport {
    static func visibleRange(
        contentOffsetX: CGFloat,
        viewportWidth: CGFloat,
        registerCount: Int
    ) -> Range<Int> {
        guard registerCount > 0, viewportWidth > 0 else { return 0..<0 }
        let minX = contentOffsetX
        let maxX = contentOffsetX + viewportWidth
        let stride = OverlayLayout.registerCardWidth + OverlayLayout.registerCardSpacing
        let padding = OverlayLayout.registerStripHorizontalPadding

        let firstCandidate =
            Int(floor((minX - padding - OverlayLayout.registerCardWidth) / stride)) + 1
        let lastCandidate = Int(ceil((maxX - padding) / stride)) - 1
        let start = max(0, firstCandidate)
        let end = min(registerCount - 1, lastCandidate)
        guard end >= start else { return 0..<0 }
        return start..<(end + 1)
    }
}
