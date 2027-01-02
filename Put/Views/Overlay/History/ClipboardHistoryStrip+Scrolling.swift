import SwiftUI

extension ClipboardHistoryStrip {
	func updateEdgeShadows(from value: StripScrollMetrics) {
		let leading = value.offsetX > 0.5
		let trailing =
			value.viewportWidth > 0
			&& value.offsetX + value.viewportWidth < value.contentWidth - 0.5
		if leading != showsLeadingEdgeShadow {
			showsLeadingEdgeShadow = leading
		}
		if trailing != showsTrailingEdgeShadow {
			showsTrailingEdgeShadow = trailing
		}
	}

	func updateVisibleRange(registerCount: Int) {
		let width = metrics.value.viewportWidth
		let offset = RegisterStripViewport.clampedContentOffset(
			metrics.value.offsetX,
			viewportWidth: width,
			registerCount: registerCount
		)
		let range = RegisterStripViewport.visibleRange(
			contentOffsetX: offset,
			viewportWidth: width,
			registerCount: registerCount
		)
		let newRange = range.isEmpty && registerCount > 0 ? 0..<1 : range
		if newRange != visibleRange {
			visibleRange = newRange
		}
	}

	func applyScrollRequest(
		_ request: ScrollRequest,
		previous: ScrollRequest
	) {
		guard store.isPresented else {
			scrollPosition.scrollTo(x: 0)
			return
		}
		// A reset clears its list synchronously, while its scroll belongs to the
		// revision that supplies the new cards.
		guard !store.isLoadingSummaries || request.revision == previous.revision
		else { return }
		let offset = metrics.value.offsetX
		let width = metrics.value.viewportWidth
		guard width > 0 else { return }

		let count = store.visibleRegisterSummaries.count
		let current = RegisterStripViewport.clampedContentOffset(
			offset,
			viewportWidth: width,
			registerCount: count
		)
		let started = request.start != previous.start
		let revealed = request.reveal != previous.reveal
		let replaced = request.revision != previous.revision
		let base = started ? 0 : current
		let target: CGFloat
		if let index = request.focusedIndex,
			started || revealed || request.focusedIndex != previous.focusedIndex
		{
			target = RegisterStripViewport.offsetRevealingCard(
				at: index,
				contentOffsetX: base,
				viewportWidth: width
			)
		} else {
			target = base
		}

		if replaced && target == offset {
			updateVisibleRange(registerCount: count)
		}
		guard
			target != offset || (scrollPosition.x.map { $0 != target } ?? false)
		else { return }
		withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.24)) {
			scrollPosition.scrollTo(x: target)
		}
	}
}
