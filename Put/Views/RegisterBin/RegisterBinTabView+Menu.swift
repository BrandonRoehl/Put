import SwiftUI

extension RegisterBinTabView {
	@ViewBuilder
	var tabMenu: some View {
		let config = store.tabMenuConfiguration(for: board)
		if config.offersRename {
			Button("Rename") {
				store.beginRenamingRegisterBin(id: board.id)
			}
		}
		if config.offersChangeColor {
			Menu("Change Color") {
				colorOptions { color in
					if board.color == color {
						Label(color.displayName, systemImage: "checkmark")
					} else {
						Text(color.displayName)
					}
				}
			}
		}
		if config.offersLock {
			Divider()
			Button("Lock Bin") {
				_ = store.lockRegisterBin(id: board.id)
			}
			.disabled(!config.isLockEnabled)
		}
		if config.offersUnlock {
			Button("Unlock Bin…") {
				store.unlockRegisterBin(id: board.id)
			}
			.disabled(!config.isUnlockEnabled)
		}
		if config.offersLock || config.offersUnlock,
			let reason = config.unavailableReason
		{
			Text(reason)
		}
		if config.offersLock {
			Divider()
		}
		if config.offersDelete {
			Button("Delete", role: .destructive) {
				onRequestDelete(board)
			}
		}
	}

	var colorChoices: some View {
		HStack(spacing: RegisterBinTabLayout.colorDotSpacing) {
			colorOptions(inline: true) { color in
				Circle()
					.fill(color.color)
					.frame(
						width: RegisterBinTabLayout.colorDotWidth,
						height: RegisterBinTabLayout.colorDotWidth
					)
					.overlay {
						if board.color == color {
							Circle().strokeBorder(Color.primary, lineWidth: 1.5)
						}
					}
			}
		}
	}

	@ViewBuilder
	private func colorOptions<Label: View>(
		inline: Bool = false,
		@ViewBuilder label: @escaping (RegisterBinPalette) -> Label
	) -> some View {
		ForEach(RegisterBinPalette.allCases, id: \.self) { color in
			colorButton(for: color, inline: inline, label: { label(color) })
		}
	}

	@ViewBuilder
	private func colorButton<Label: View>(
		for color: RegisterBinPalette,
		inline: Bool,
		@ViewBuilder label: () -> Label
	) -> some View {
		if inline {
			Button {
				recolor(color)
			} label: {
				label()
			}
			.buttonStyle(PressFeedbackButtonStyle(reduceMotion: reduceMotion))
			.focusable(false)
			.accessibilityLabel(color.displayName)
			.accessibilityAddTraits(
				board.color == color ? .isSelected : AccessibilityTraits()
			)
			.help(color.displayName)
		} else {
			Button {
				recolor(color)
			} label: {
				label()
			}
		}
	}

	private func recolor(_ color: RegisterBinPalette) {
		do {
			try store.recolorRegisterBin(id: board.id, color: color)
		} catch {
			store.showNotice("Could not change Bin color.")
		}
	}
}
