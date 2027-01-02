import SwiftUI

extension ClipboardHistoryStrip {
	func stripScrollView(
		geometry: GeometryProxy,
		cardHeight: CGFloat
	) -> some View {
		ScrollView(.horizontal, showsIndicators: false) {
			LazyHStack(spacing: OverlayLayout.registerCardSpacing) {
				ForEach(store.visibleRegisterSummaries, id: \.id) { summary in
					Group {
						if let loaded = store.displayedRegister(for: summary.id)
						{
							card(
								for: loaded,
								height: cardHeight,
								dragPayload: store.dragPayload(
									for: loaded.snapshot
								)
							)
						} else {
							RegisterCardPlaceholderView()
								.frame(
									width: OverlayLayout.registerCardWidth,
									height: cardHeight
								)
						}
					}
					.id(summary.id)
				}
			}
			.padding(.horizontal, OverlayLayout.registerStripHorizontalPadding)
			.padding(.vertical, OverlayLayout.registerStripVerticalPadding)
			.background(RegisterStripWheelMonitor())
			.animation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
				content in
				content.opacity(store.isPreparingVisibleRegisters ? 0.8 : 1)
			}
		}
		// Let the overlay's rounded boundary clip card shadows instead of the strip.
		.scrollClipDisabled()
		.scrollPosition($scrollPosition)
		.onScrollGeometryChange(for: StripScrollMetrics.self) { geometry in
			StripScrollMetrics(
				offsetX: geometry.contentOffset.x,
				viewportWidth: geometry.containerSize.width,
				contentWidth: geometry.contentSize.width
			)
		} action: { _, newValue in
			metrics.value = newValue
			store.updateViewportGeometry(
				offset: newValue.offsetX,
				width: newValue.viewportWidth
			)
			updateEdgeShadows(from: newValue)
			updateVisibleRange(
				registerCount: store.visibleRegisterSummaries.count
			)
		}
		.overlay(alignment: .leading) {
			if showsLeadingEdgeShadow {
				StripEdgeShadow(color: edgeShadowColor, isLeading: true)
					.transition(.opacity)
			}
		}
		.overlay(alignment: .trailing) {
			if showsTrailingEdgeShadow {
				StripEdgeShadow(color: edgeShadowColor, isLeading: false)
					.transition(.opacity)
			}
		}
		.animation(
			reduceMotion ? nil : .easeInOut(duration: 0.34),
			value: showsLeadingEdgeShadow
		)
		.animation(
			reduceMotion ? nil : .easeInOut(duration: 0.34),
			value: showsTrailingEdgeShadow
		)
		.onAppear {
			metrics.value = StripScrollMetrics(
				offsetX: 0,
				viewportWidth: geometry.size.width,
				contentWidth: 0
			)
			store.updateViewportGeometry(offset: 0, width: geometry.size.width)
			updateVisibleRange(
				registerCount: store.visibleRegisterSummaries.count
			)
		}
		.task(id: visibleRange) {
			await store.setVisibleRange(visibleRange)
		}
		.onChange(of: scrollRequest) { previous, request in
			applyScrollRequest(request, previous: previous)
		}
	}
}
