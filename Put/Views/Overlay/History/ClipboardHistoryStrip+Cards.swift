import SwiftUI

extension ClipboardHistoryStrip {
	func card(
		for loaded: LoadedRegister,
		height: CGFloat,
		dragPayload: RegisterDragPayload
	) -> some View {
		let registerID = loaded.snapshot.id
		let isSelected = store.isRegisterSelected(registerID)
		let selectedCount =
			isSelected
			? store.selectedRegisterIDsInVisibleOrder.count : 0
		let cardView = RegisterCardView(
			presentation: loaded.presentation,
			isSelected: isSelected,
			isFocused: store.isRegisterFocused(registerID),
			quickPasteBadge: store.quickPasteBadge(forRegisterID: registerID),
			plainTextModifierGlyph: store.activePlainTextGlyph,
			registerBinContext: store.registerBinContext(
				forRegisterID: registerID
			),
			onLocate: { referenceIndex in
				store.presentLocatePanel(
					registerID: registerID,
					referenceIndex: referenceIndex
				)
			},
			searchHighlightQuery: store.displayedSearchQuery,
			onTap: { action in
				switch action {
				case .commit:
					store.commit(registerID: registerID)
				case .select:
					store.selectRegister(registerID: registerID)
				case .toggleSelection:
					store.toggleSelection(registerID: registerID)
				case .extendSelection:
					store.extendSelection(to: registerID)
				}
			}
		)
		.frame(
			width: OverlayLayout.registerCardWidth,
			height: height
		)
		return
			cardView
			.background(
				RegisterCardContextClickMonitor {
					store.prepareContextMenu(for: registerID)
				}
			)
			.popover(
				isPresented: Binding(
					get: { store.isPreviewPresented(for: registerID) },
					set: { presented in
						if !presented { store.dismissPreview() }
					}
				),
				attachmentAnchor: .rect(.bounds),
				arrowEdge: .bottom
			) {
				RegisterPreviewView(
					loaded: loaded,
					onLocate: { referenceIndex in
						store.presentLocatePanel(
							registerID: registerID,
							referenceIndex: referenceIndex
						)
					},
					onWindowNumberChange: { windowNumber in
						store.setPreviewPopoverWindowNumber(windowNumber)
					},
					highlightQuery: store.displayedSearchQuery
				)
			}
			.draggable(dragPayload) {
				cardView.overlay(alignment: .topTrailing) {
					if isSelected, selectedCount > 1 {
						Text(
							selectedCount,
							format: .number
						)
						.font(.caption.bold())
						.foregroundStyle(.white)
						.padding(6)
						.background(.blue, in: Circle())
						.padding(6)
					}
				}
			}
			.contextMenu {
				cardContextMenu(for: registerID, source: loaded.snapshot)
			}
	}

	@ViewBuilder
	func cardContextMenu(
		for registerID: UUID,
		source: RegisterSnapshot
	) -> some View {
		Menu("Move to Bin") {
			ForEach(
				store.contextMenuMoveDestinations(
					for: registerID,
					source: source
				),
				id: \.id
			) {
				board in
				Button(board.name) {
					let target = store.prepareContextMenu(for: registerID)
					if target.isBulk {
						try? store.moveSelectedRegisters(to: board.id)
					} else {
						try? store.moveRegister(id: registerID, to: board.id)
					}
				}
			}
		}
		Divider()
		Button("Delete", role: .destructive) {
			let target = store.prepareContextMenu(for: registerID)
			if target.isBulk {
				try? store.deleteSelectedRegisters()
			} else {
				try? store.deleteRegister(id: registerID)
			}
		}
	}
}
