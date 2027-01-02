import SwiftUI

/// History capacity slider, staged commit controls, and destructive clear action.
struct SettingsHistorySectionView: View {
	let model: GeneralSettingsModel
	let syncModel: SyncSettingsModel
	@State var draftIndex: Int
	@State var capacityConfirmation: HistoryCapacityConfirmation?
	@State var capacityError: String?
	@State private var clearConfirmation: ClearHistoryConfirmation?

	init(model: GeneralSettingsModel, syncModel: SyncSettingsModel) {
		self.model = model
		self.syncModel = syncModel
		_draftIndex = State(initialValue: model.historyCapacityIndex)
	}

	var draftCapacity: Int {
		HistoryCapacity.allowedCounts[clampedDraftIndex(draftIndex)]
	}

	var body: some View {
		Section {
			LabeledContent("Clipboard History limit") {
				Text(HistoryCapacity.label(for: draftCapacity))
					.monospacedDigit()
					.foregroundStyle(.secondary)
			}
			capacityControls
			clearHistoryControls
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
		.alert(
			HistoryCapacityCopy.title,
			isPresented: Binding(
				get: { capacityConfirmation != nil },
				set: {
					if !$0 { capacityConfirmation = nil }
				}
			),
			presenting: capacityConfirmation
		) { confirmation in
			Button(
				HistoryCapacityCopy.confirmTitle(
					for: confirmation.proposedCount
				),
				role: .destructive
			) {
				capacityConfirmation = nil
				confirmCapacityReduction(confirmation)
			}
			Button(HistoryCapacityCopy.cancelTitle, role: .cancel) {
				cancelDraftHistoryCapacity()
			}
		} message: { confirmation in
			Text(HistoryCapacityCopy.message(for: confirmation))
		}
		.onChange(of: model.historyCapacity) { _, newValue in
			if let confirmation = capacityConfirmation,
				confirmation.committedCount != newValue
			{
				capacityConfirmation = nil
			}
			if capacityConfirmation == nil {
				draftIndex = HistoryCapacity.index(for: newValue)
			}
		}
	}

	private func requestClear() {
		clearConfirmation = ClearHistoryConfirmation(
			syncEnabled: syncModel.isEnabled
		)
	}

	private var clearHistoryControls: some View {
		VStack(alignment: .leading, spacing: 8) {
			Button(ClearClipboardHistoryCopy.buttonTitle, action: requestClear)
				.controlSize(.small)
			if let error = model.clearClipboardHistoryError {
				HStack(alignment: .firstTextBaseline, spacing: 8) {
					Text(error)
						.font(.caption)
						.foregroundStyle(.red)
					Button(
						ClearClipboardHistoryCopy.retryTitle,
						action: requestClear
					)
					.controlSize(.small)
					Button(ClearClipboardHistoryCopy.dismissTitle) {
						model.dismissClearClipboardHistoryError()
					}
					.controlSize(.small)
				}
			}
		}
	}
}

private struct ClearHistoryConfirmation: Identifiable {
	let id = UUID()
	let syncEnabled: Bool
}
