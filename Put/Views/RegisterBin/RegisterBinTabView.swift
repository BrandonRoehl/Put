import SwiftUI

/// One RegisterBin tab with tinted glyph, active pill, lock state, inline rename, and context menu.
struct RegisterBinTabView: View {
	let board: RegisterBinSnapshot
	let isActive: Bool
	let isEditing: Bool
	let isLocked: Bool
	let store: OverlayStore
	@Binding var renameDraft: RegisterBinRenameDraft
	@FocusState.Binding var isNameFocused: Bool
	let onRequestDelete: (RegisterBinSnapshot) -> Void

	@State var isHovered = false
	@Environment(\.accessibilityReduceMotion) var reduceMotion

	var isCustom: Bool {
		board.isCustom
	}

	var tint: Color {
		board.isClipboardHistory
			? RegisterBinPalette.clipboardHistoryColor
			: board.color.color
	}

	var accessibilityTabLabel: String {
		isLocked ? "\(board.name), locked" : board.name
	}

	var body: some View {
		Group {
			if isCustom {
				tabContent
					.contextMenu {
						tabMenu
					}
					.draggable(PutDragPayload.registerBinTab(board.id))
			} else {
				tabContent
					.contextMenu {
						tabMenu
					}
			}
		}
		.dropDestination(for: PutDragPayload.self) { items, _ in
			store.handleDrop(items, onto: board.id)
		}
	}
}
