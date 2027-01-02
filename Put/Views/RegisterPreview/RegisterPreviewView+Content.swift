import SwiftUI

extension RegisterPreviewView {
	@ViewBuilder var previewContent: some View {
		if highlightQuery.isEmpty {
			ScrollView(.vertical) {
				LazyVStack(alignment: .leading, spacing: 14) {
					let items = contentItems
					ForEach(items.indices, id: \.self) { index in
						RegisterPreviewItemView(
							item: items[index],
							fontScale: scale,
							onLocate: onLocate
						)
					}
				}
				.modifier(RegisterPreviewContentInsets())
			}
			.frame(height: contentHeightLimit)
		} else if let indexedPreview,
			indexedPreview.revision == presentation.revision
		{
			searchedPreview(indexedPreview.layout)
		} else {
			let revision = presentation.revision
			ProgressView()
				.controlSize(.small)
				.frame(
					maxWidth: .infinity,
					minHeight: RegisterPreviewLayout.minimumContentHeight
				)
				.task(id: revision, priority: .userInitiated) {
					guard
						let layout =
							try? await RegisterPreviewSearchLayout.prepare(
								contentItems
							),
						!Task.isCancelled
					else { return }
					indexedPreview = (revision, layout)
				}
		}
	}

	private func searchedPreview(_ layout: RegisterPreviewSearchLayout)
		-> some View
	{
		let request = highlightRequest
		return ScrollView(.vertical) {
			LazyVStack(alignment: .leading, spacing: 0) {
				ForEach(layout.rows, id: \.self) { row in
					searchedRow(
						layout.row(at: row),
						first: row == layout.rows.lowerBound
					)
				}
			}
			.scrollTargetLayout()
			.modifier(RegisterPreviewContentInsets())
		}
		.frame(height: contentHeightLimit)
		.scrollPosition($scrollPosition, anchor: .top)
		.task(id: request, priority: .userInitiated) {
			await scrollTarget.prepare(request) {
				try await layout.firstMatchRow(
					query: request.query,
					locale: request.locale
				)
			}
		}
		.onChange(of: scrollTarget.result?.request, initial: true) {
			guard let result = scrollTarget.result,
				result.request == request,
				let row = result.value,
				layout.rows.contains(row)
			else { return }
			// The ID belongs to the installed scroll target layout; the row
			// need not be instantiated before SwiftUI can scroll to it.
			scrollPosition.scrollTo(id: row, anchor: .top)
		}
		.onDisappear { scrollTarget.invalidate() }
	}

	@ViewBuilder private func searchedRow(
		_ row: RegisterPreviewSearchLayout.Row,
		first: Bool
	) -> some View {
		switch row {
		case .line(let text, let isMonospaced, let startsItem, let context):
			RegisterPreviewTextLine(
				text: text,
				fontSize: 14 * scale,
				isMonospaced: isMonospaced,
				highlightQuery: highlightQuery,
				highlightRevision: presentation.revision,
				highlightContext: context
			)
			.padding(.top, startsItem && !first ? 14 : 0)
		case .item(let item):
			RegisterPreviewItemView(
				item: item,
				fontScale: scale,
				onLocate: onLocate,
				highlightQuery: highlightQuery,
				highlightRevision: presentation.revision
			)
			.padding(.top, first ? 0 : 14)
		}
	}
}
