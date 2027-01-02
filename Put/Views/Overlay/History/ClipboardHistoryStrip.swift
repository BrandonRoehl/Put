import AppKit
import SwiftUI

struct StripScrollMetrics: Equatable {
	var offsetX: CGFloat
	var viewportWidth: CGFloat
	var contentWidth: CGFloat
}

final class StripMetricsBox {
	var value = StripScrollMetrics(
		offsetX: 0,
		viewportWidth: 0,
		contentWidth: 0
	)
}

/// Horizontal strip of the active RegisterBin's visible Register cards.
struct ClipboardHistoryStrip: View {
	let store: OverlayStore

	@State var scrollPosition = ScrollPosition()
	@State var metrics = StripMetricsBox()
	@State var visibleRange: Range<Int> = 0..<0
	@State var showsLeadingEdgeShadow = false
	@State var showsTrailingEdgeShadow = false
	@Environment(\.accessibilityReduceMotion) var reduceMotion
	@Environment(\.colorScheme) var colorScheme

	var edgeShadowColor: Color {
		Color.black.opacity(colorScheme == .dark ? 0.52 : 0.2)
	}

	struct ScrollRequest: Equatable {
		let revision: Int
		let start: Int
		let reveal: Int
		let focusedIndex: Int?
	}

	var scrollRequest: ScrollRequest {
		ScrollRequest(
			revision: store.displayedRevision,
			start: store.scrollToStartToken,
			reveal: store.scrollToSelectionToken,
			focusedIndex: store.focusedRegisterIndex
		)
	}

	var body: some View {
		GeometryReader { geometry in
			let cardHeight = OverlayLayout.registerCardHeight(
				forStripHeight: geometry.size.height
			)
			ZStack(alignment: .topLeading) {
				stripScrollView(geometry: geometry, cardHeight: cardHeight)
				if let state = store.emptyState, store.isPresented {
					EmptyRegisterBinStateView(state: state)
						.frame(maxWidth: .infinity, maxHeight: .infinity)
				}
			}
			.frame(width: geometry.size.width, height: geometry.size.height)
		}
	}
}
