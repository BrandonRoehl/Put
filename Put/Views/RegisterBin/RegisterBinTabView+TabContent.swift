import SwiftUI

extension RegisterBinTabView {
	@ViewBuilder
	var tabContent: some View {
		if isEditing {
			tabBody
		} else {
			Button {
				store.selectRegisterBin(id: board.id)
			} label: {
				tabBody
			}
			.buttonStyle(PressFeedbackButtonStyle(reduceMotion: reduceMotion))
			.onHover { hovering in
				isHovered = hovering
			}
			.accessibilityLabel(Text(accessibilityTabLabel))
			.accessibilityAddTraits(isActive ? .isSelected : [])
		}
	}

	private var iconName: String {
		if board.isClipboardHistory {
			return isActive ? "clipboard.fill" : "clipboard"
		}
		return isActive ? "square.stack.fill" : "square.stack"
	}

	private var tabBody: some View {
		HStack(spacing: RegisterBinTabLayout.contentSpacing) {
			Image(systemName: iconName)
				.font(.system(size: 12, weight: .medium))
				.symbolRenderingMode(.hierarchical)
				.foregroundStyle(tint)
				.frame(width: RegisterBinTabLayout.iconWidth)
				.accessibilityHidden(true)
			if isEditing {
				nameField
				if isCustom {
					colorChoices
				}
			} else {
				Text(board.name)
					.font(
						.system(
							size: RegisterBinTabLayout.baseFontSize,
							weight: .medium
						)
					)
					.foregroundStyle(.primary)
					.lineLimit(1)
				if isLocked {
					Image(systemName: "lock.fill")
						.font(.system(size: 10, weight: .semibold))
						.foregroundStyle(.secondary)
						.frame(width: RegisterBinTabLayout.lockIconWidth)
						.accessibilityHidden(true)
				}
			}
		}
		.padding(.horizontal, RegisterBinTabLayout.horizontalPadding)
		.padding(.vertical, 6)
		.background(Color.primary.opacity(backgroundOpacity), in: Capsule())
		.contentShape(Capsule())
		.animation(
			reduceMotion ? nil : .easeOut(duration: 0.12),
			value: backgroundOpacity
		)
	}

	private var backgroundOpacity: Double {
		if isActive { return 0.15 }
		return isHovered ? 0.08 : 0
	}
}
