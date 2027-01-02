import SwiftUI

extension SettingsHistorySectionView {
	var capacityControls: some View {
		VStack(alignment: .leading, spacing: 8) {
			Slider(
				value: Binding(
					get: { Double(draftIndex) },
					set: {
						draftIndex = clampedDraftIndex(Int($0.rounded()))
					}
				),
				in: 0...Double(HistoryCapacity.allowedCounts.count - 1),
				step: 1
			) {
				Text("History capacity")
			}
			.padding([.leading, .trailing], 8)
			.labelsHidden()
			.accessibilityValue(HistoryCapacity.label(for: draftCapacity))
			.accessibilityIdentifier(
				"settings.general.historyCapacity.slider"
			)
			capacityLabels
			capacityActions
			if let capacityError {
				HStack(alignment: .firstTextBaseline, spacing: 8) {
					Text(capacityError)
						.font(.caption)
						.foregroundStyle(.red)
					Button(HistoryCapacityCopy.dismissTitle) {
						self.capacityError = nil
					}
					.controlSize(.small)
				}
			}
		}
	}

	private var capacityActions: some View {
		HStack(spacing: 8) {
			Button(HistoryCapacityCopy.applyTitle) {
				applyDraftHistoryCapacity()
			}
			.disabled(!hasPendingCapacityChange)
			.accessibilityIdentifier(
				"settings.general.historyCapacity.apply"
			)
			Button(HistoryCapacityCopy.cancelTitle) {
				cancelDraftHistoryCapacity()
			}
			.disabled(!hasPendingCapacityChange)
			.accessibilityIdentifier(
				"settings.general.historyCapacity.cancel"
			)
		}
		.controlSize(.small)
	}

	private var capacityLabels: some View {
		HStack(spacing: 0) {
			ForEach(
				Array(HistoryCapacity.allowedCounts.enumerated()),
				id: \.element
			) { index, count in
				Text(HistoryCapacity.label(for: count))
					.font(
						.caption2.weight(
							index == draftIndex ? .semibold : .regular
						)
					)
					.foregroundStyle(
						index == draftIndex ? Color.primary : Color.secondary
					)
					.frame(
						maxWidth: .infinity,
						alignment: alignment(for: index)
					)
			}
		}
	}

	private var hasPendingCapacityChange: Bool {
		draftCapacity != model.historyCapacity
	}

	func clampedDraftIndex(_ index: Int) -> Int {
		min(max(index, 0), HistoryCapacity.allowedCounts.count - 1)
	}

	func resetProposalToCommitted() {
		capacityConfirmation = nil
		draftIndex = model.historyCapacityIndex
	}

	func applyDraftHistoryCapacity() {
		capacityError = nil
		let outcome = model.requestHistoryCapacityChange(
			to: draftCapacity,
			syncEnabled: syncModel.isEnabled
		)
		switch outcome {
		case .unchanged, .committed, .staleProposal:
			draftIndex = model.historyCapacityIndex
		case .confirmationRequired(let confirmation):
			capacityConfirmation = confirmation
		case .failed:
			capacityError = HistoryCapacityCopy.failureMessage
			draftIndex = model.historyCapacityIndex
		}
	}

	func cancelDraftHistoryCapacity() {
		capacityError = nil
		resetProposalToCommitted()
	}

	func confirmCapacityReduction(_ confirmation: HistoryCapacityConfirmation) {
		capacityError = nil
		let outcome = model.confirmHistoryCapacityChange(
			confirmation,
			syncEnabled: syncModel.isEnabled
		)
		switch outcome {
		case .unchanged, .committed, .staleProposal:
			draftIndex = model.historyCapacityIndex
		case .confirmationRequired(let fresh):
			Task { @MainActor in
				capacityConfirmation = fresh
			}
		case .failed:
			capacityError = HistoryCapacityCopy.failureMessage
			draftIndex = model.historyCapacityIndex
		}
	}

	private func alignment(for index: Int) -> Alignment {
		if index == 0 { return .leading }
		if index == HistoryCapacity.allowedCounts.count - 1 { return .trailing }
		return .center
	}
}
