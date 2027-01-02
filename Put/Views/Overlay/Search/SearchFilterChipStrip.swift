import SwiftUI

struct SearchFilterChipStrip: View {
	let chips: [SearchFilterChip]
	let layout: SearchFilterChipLayout
	let store: OverlayStore
	let onRemove: (SearchFilterChip) -> Void

	@State private var clippedEdges: Edge.Set = []
	@Environment(\.accessibilityReduceMotion) private var reduceMotion

	var body: some View {
		Group {
			if layout.overflows {
				scrollingChips
			} else {
				HStack(spacing: SearchFilterChipLayout.spacing) {
					chipViews
				}
				.fixedSize()
			}
		}
		.frame(width: layout.width)
		.animation(
			reduceMotion ? nil : .easeOut(duration: 0.18),
			value: chips.count
		)
	}

	private var chipViews: some View {
		ForEach(chips.enumerated(), id: \.element.id) { index, chip in
			SearchFilterChipView(
				chip: chip,
				nameWidth: layout.nameWidth(at: index, for: chip),
				store: store,
				onRemove: { onRemove(chip) }
			)
			.transition(
				.opacity.combined(with: .scale(scale: 0.85, anchor: .leading))
			)
		}
	}

	private var scrollingChips: some View {
		ScrollViewReader { proxy in
			ScrollView(.horizontal) {
				LazyHStack(spacing: SearchFilterChipLayout.spacing) {
					chipViews
				}
			}
			.scrollIndicators(.hidden)
			.defaultScrollAnchor(.trailing)
			.onScrollGeometryChange(for: Edge.Set.self) { geometry in
				var edges: Edge.Set = []
				if geometry.visibleRect.minX > 0.5 {
					edges.insert(.leading)
				}
				if geometry.visibleRect.maxX < geometry.contentSize.width - 0.5
				{
					edges.insert(.trailing)
				}
				return edges
			} action: { _, edges in
				clippedEdges = edges
			}
			.mask(edgeFade)
			.onChange(of: chips.last?.id) { _, id in
				guard let id else { return }
				withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) {
					proxy.scrollTo(id, anchor: .trailing)
				}
			}
		}
	}

	private var edgeFade: some View {
		HStack(spacing: 0) {
			if clippedEdges.contains(.leading) {
				LinearGradient(
					colors: [.clear, .black],
					startPoint: .leading,
					endPoint: .trailing
				)
				.frame(width: 14)
			}
			Rectangle().fill(.black)
			if clippedEdges.contains(.trailing) {
				LinearGradient(
					colors: [.black, .clear],
					startPoint: .leading,
					endPoint: .trailing
				)
				.frame(width: 14)
			}
		}
	}
}
