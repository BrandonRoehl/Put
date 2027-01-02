import SwiftUI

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
