import SwiftUI

/// Inline explanation and retry control for a Settings write that failed.
struct SettingsSaveFailureView: View {
	let failure: SettingsSaveFailure
	let identifier: String
	let retry: () -> Void

	var body: some View {
		HStack(alignment: .firstTextBaseline, spacing: 8) {
			Text(failure.message)
				.font(.caption)
				.foregroundStyle(.red)
				.fixedSize(horizontal: false, vertical: true)
			Button(SettingsSaveCopy.retryTitle, action: retry)
				.controlSize(.small)
				.accessibilityIdentifier("\(identifier).retry")
		}
		.accessibilityElement(children: .contain)
		.accessibilityIdentifier(identifier)
	}
}
