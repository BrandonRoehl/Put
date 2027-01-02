import SwiftUI

extension SettingsMCPView {
	@ViewBuilder
	var portRows: some View {
		LabeledContent(MCPPresentation.portTitle) {
			HStack(spacing: 4) {
				TextField(
					MCPPresentation.portFieldLabel,
					text: Binding(
						get: { portEditor.draft },
						set: { portEditor.setDraft($0) }
					)
				)
				.labelsHidden()
				.frame(width: 68)
				.multilineTextAlignment(.trailing)
				.focused($portFieldFocused)
				.onSubmit { portEditor.submit() }
				.accessibilityLabel(MCPPresentation.portFieldLabel)
				.accessibilityIdentifier("settings.mcp.port")
				Stepper(
					MCPPresentation.portStepperLabel,
					onIncrement: { portEditor.step(by: 1) },
					onDecrement: { portEditor.step(by: -1) }
				)
				.labelsHidden()
				.accessibilityLabel(MCPPresentation.portStepperLabel)
				.accessibilityValue(portEditor.stepperAccessibilityValue)
				.accessibilityIdentifier("settings.mcp.portStepper")
			}
		}
		if let message = model.portErrorMessage {
			errorText(message)
		}
		if let message = model.serverErrorMessage {
			errorText(message)
		}
	}

	func errorText(_ message: String) -> some View {
		Text(message)
			.font(.caption)
			.foregroundStyle(Color.red)
			.fixedSize(horizontal: false, vertical: true)
			.accessibilityLabel(message)
			.accessibilityIdentifier("settings.mcp.portError")
	}
}
