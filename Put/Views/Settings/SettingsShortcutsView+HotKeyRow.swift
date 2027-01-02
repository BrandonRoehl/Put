import SwiftUI

extension SettingsShortcutsView {
	func hotKeyRow(_ row: ShortcutRowModel) -> some View {
		HStack(spacing: 8) {
			Text(row.title)
			Spacer(minLength: 12)
			Button {
				model.beginRecording(for: row.action)
				recordingFocus = row.action
			} label: {
				Text(row.value)
					.font(
						.system(
							size: 12,
							weight: row.isRecording ? .semibold : .regular
						)
					)
					.foregroundStyle(
						row.isRecording
							? Color.accentColor
							: (row.isBound ? Color.primary : Color.secondary)
					)
					.lineLimit(1)
					.minimumScaleFactor(0.8)
					.frame(minWidth: 116)
					.padding(.horizontal, 10)
					.padding(.vertical, 5)
					.background(
						Color.primary.opacity(0.06),
						in: RoundedRectangle(
							cornerRadius: 6,
							style: .continuous
						)
					)
					.overlay {
						RoundedRectangle(cornerRadius: 6, style: .continuous)
							.strokeBorder(
								row.isRecording
									? Color.accentColor
									: Color.primary.opacity(0.12),
								lineWidth: row.isRecording ? 1.5 : 1
							)
					}
			}
			.buttonStyle(.plain)
			.focusable()
			.focused($recordingFocus, equals: row.action)
			.accessibilityLabel("\(row.title) shortcut")
			.accessibilityValue(row.value)
			Button(ShortcutsPresentation.restoreDefaultButtonTitle) {
				model.restoreDefaultBinding(for: row.action)
			}
			.buttonStyle(.plain)
			.foregroundStyle(.secondary)
			.frame(width: 22, height: 22)
			.disabled(!row.canRestoreDefault)
			.accessibilityLabel("Restore default \(row.title)")
			Button(ShortcutsPresentation.clearButtonTitle) {
				model.clearBinding(for: row.action)
			}
			.buttonStyle(.plain)
			.foregroundStyle(.secondary)
			.frame(width: 22, height: 22)
			.disabled(!row.isBound)
			.accessibilityLabel("Clear \(row.title)")
		}
	}

	func modifierPicker(
		label: String,
		selection: PlainTextModifier,
		set: @escaping @MainActor @Sendable (PlainTextModifier) -> Void
	) -> some View {
		Picker(
			label,
			selection: Binding(get: { selection }, set: set)
		) {
			ForEach(model.modifierOptions, id: \.self) { option in
				Text(option.pickerLabel).tag(option)
			}
		}
		.labelsHidden()
		.pickerStyle(.menu)
		.frame(width: 146)
		.accessibilityLabel("\(label) modifier")
	}

	func inlineMessage(_ message: String) -> some View {
		Text(message)
			.font(.caption)
			.foregroundStyle(.red)
			.fixedSize(horizontal: false, vertical: true)
	}
}
