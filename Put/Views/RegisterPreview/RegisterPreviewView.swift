import AppKit
import SwiftUI

/// Full-detail preview of one selected Register, shown in the anchored popover.
struct RegisterPreviewView: View {
	let loaded: LoadedRegister
	let onLocate: (Int) -> Void
	let onWindowNumberChange: (Int?) -> Void
	var highlightQuery: String = ""

	@State private var contentHeight: CGFloat = 0
	@State var indexedPreview:
		(revision: UUID, layout: RegisterPreviewSearchLayout)?
	@State var scrollPosition = ScrollPosition(idType: Int.self)
	@State var scrollTarget = SearchHighlightPreparation<Int?>()
	@Environment(\.colorScheme) var colorScheme
	@Environment(\.locale) private var locale

	var presentation: RegisterCardPresentation {
		loaded.presentation
	}

	var metadata: RegisterCardMetadata {
		presentation.metadata
	}

	private var screenHeight: CGFloat {
		(NSScreen.main ?? NSScreen.screens.first)?.visibleFrame.height ?? 900
	}

	var scale: CGFloat {
		SystemTextSize.shared.scale
	}

	var body: some View {
		VStack(spacing: 0) {
			header
			Divider()
			previewContent
		}
		.frame(width: RegisterPreviewLayout.width)
		.background(CardPalette.surface)
		.onPreferenceChange(RegisterPreviewContentHeightKey.self) { height in
			contentHeight = height
		}
		.background(
			RegisterPreviewWindowReader(
				onWindowNumberChange: onWindowNumberChange
			)
		)
	}

	var contentItems: [RegisterPreviewContentItem] {
		presentation.previewItems.isEmpty
			? [.text(loaded.snapshot.text ?? "")]
			: presentation.previewItems
	}

	var contentHeightLimit: CGFloat {
		RegisterPreviewLayout.clampedContentHeight(
			measured: contentHeight,
			screenHeight: screenHeight,
			headerHeight: RegisterPreviewLayout.headerHeight(forScale: scale)
		)
	}

	var highlightRequest: SearchHighlightRequest {
		SearchHighlightRequest(
			revision: presentation.revision,
			query: highlightQuery,
			locale: locale
		)
	}
}

private struct RegisterPreviewWindowReader: NSViewRepresentable {
	let onWindowNumberChange: (Int?) -> Void

	func makeNSView(context: Context) -> RegisterPreviewWindowView {
		let view = RegisterPreviewWindowView()
		view.onWindowNumberChange = onWindowNumberChange
		return view
	}

	func updateNSView(_ nsView: RegisterPreviewWindowView, context: Context) {
		nsView.onWindowNumberChange = onWindowNumberChange
	}
}

private final class RegisterPreviewWindowView: NSView {
	var onWindowNumberChange: ((Int?) -> Void)?

	override func viewDidMoveToWindow() {
		super.viewDidMoveToWindow()
		onWindowNumberChange?(window?.windowNumber)
	}
}
