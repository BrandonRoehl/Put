import SwiftUI

/// History capacity slider, snap labels, and destructive clear action with confirmation.
struct SettingsHistorySectionView: View {
	let model: GeneralSettingsModel
	let syncModel: SyncSettingsModel
	@State private var clearConfirmation: ClearHistoryConfirmation?

	var body: some View {
		Section {
			LabeledContent("Clipboard History limit") {
				Text(HistoryCapacity.label(for: model.historyCapacity))
					.monospacedDigit()
					.foregroundStyle(.secondary)
			}
			VStack(alignment: .leading, spacing: 8) {
				Slider(
					value: Binding(
						get: { Double(model.historyCapacityIndex) },
						set: {
							model.setHistoryCapacityIndex(Int($0.rounded()))
						}
					),
					in: 0...Double(HistoryCapacity.allowedCounts.count - 1),
					step: 1
				) {
					Text("History capacity")
				}
				.padding([.leading, .trailing], 8)
				.labelsHidden()
				.accessibilityValue(
					HistoryCapacity.label(for: model.historyCapacity)
				)
				capacityLabels
			}
			Button(ClearClipboardHistoryCopy.buttonTitle) {
				clearConfirmation = ClearHistoryConfirmation(
					syncEnabled: syncModel.isEnabled
				)
			}
			.controlSize(.small)
			if let error = model.clearClipboardHistoryError {
				HStack(alignment: .firstTextBaseline, spacing: 8) {
					Text(error)
						.font(.caption)
						.foregroundStyle(.red)
					Button(ClearClipboardHistoryCopy.retryTitle) {
						model.clearClipboardHistory()
					}
					.controlSize(.small)
					Button(ClearClipboardHistoryCopy.dismissTitle) {
						model.dismissClearClipboardHistoryError()
					}
					.controlSize(.small)
				}
			}
		} header: {
			Text("History capacity")
		} footer: {
			Text("Applies to Clipboard History only.")
		}
		.alert(
			ClearClipboardHistoryCopy.title,
			isPresented: Binding(
				get: { clearConfirmation != nil },
				set: {
					if !$0 { clearConfirmation = nil }
				}
			),
			presenting: clearConfirmation
		) { confirmation in
			Button(ClearClipboardHistoryCopy.confirmTitle, role: .destructive) {
				let liveSyncEnabled = syncModel.isEnabled
				guard confirmation.syncEnabled == liveSyncEnabled else {
					clearConfirmation = nil
					Task { @MainActor in
						clearConfirmation = ClearHistoryConfirmation(
							syncEnabled: liveSyncEnabled
						)
					}
					return
				}
				clearConfirmation = nil
				model.clearClipboardHistory()
			}
			Button(ClearClipboardHistoryCopy.cancelTitle, role: .cancel) {
				clearConfirmation = nil
			}
		} message: { confirmation in
			Text(
				ClearClipboardHistoryCopy.message(
					syncEnabled: confirmation.syncEnabled
				)
			)
		}
	}

	private var capacityLabels: some View {
		HStack(spacing: 0) {
			ForEach(
				Array(HistoryCapacity.allowedCounts.enumerated()),
				id: \.element
			) {
				index,
				count in
				Text(HistoryCapacity.label(for: count))
					.font(
						.caption2.weight(
							index == model.historyCapacityIndex
								? .semibold : .regular
						)
					)
					.foregroundStyle(
						index == model.historyCapacityIndex
							? Color.primary : Color.secondary
					)
					.frame(
						maxWidth: .infinity,
						alignment: alignment(for: index)
					)
			}
		}
	}

	private func alignment(for index: Int) -> Alignment {
		if index == 0 { return .leading }
		if index == HistoryCapacity.allowedCounts.count - 1 { return .trailing }
		return .center
	}
}

private struct ClearHistoryConfirmation: Identifiable {
	let id = UUID()
	let syncEnabled: Bool
}

#if DEBUG
	#Preview("History") {
		let store = SettingsPreview.store()
		Form {
			SettingsHistorySectionView(
				model: SettingsPreview.general(store: store),
				syncModel: SettingsPreview.sync(store: store)
			)
		}
		.formStyle(.grouped)
		.frame(width: 600, height: 400)
	}

	#Preview("Privacy") {
		Form {
			SettingsPrivacySectionView(model: SettingsPreview.general())
		}
		.formStyle(.grouped)
		.frame(width: 600, height: 400)
	}
#endif

/// Reactive pasteboard privacy status and System Settings shortcut when restricted.
struct SettingsPrivacySectionView: View {
	let model: GeneralSettingsModel

	var body: some View {
		Section {
			LabeledContent(PasteboardAccessSettings.title) {
				Text(model.pasteboardAccessSettings.statusLabel)
					.foregroundStyle(.secondary)
			}
			if let title = model.pasteboardAccessSettings
				.openSystemSettingsButtonTitle
			{
				Button(title) {
					model.openPasteboardSystemSettings()
				}
				.controlSize(.small)
			}
			Toggle(
				"Show Put during screen sharing",
				isOn: Binding(
					get: { model.showPutDuringScreenSharing },
					set: { model.setShowPutDuringScreenSharing($0) }
				)
			)
			.toggleStyle(.checkbox)
		} header: {
			Text("Privacy")
		} footer: {
			Text(
				"Explicit commits remain available while background capture is paused. "
					+ "When off, Put's overlay and notices are removed from screen sharing "
					+ "and recordings."
			)
		}
	}
}
