import SwiftUI

extension SettingsMCPView {
	var tokenDisplayValue: String {
		if model.token.isEmpty {
			return MCPPresentation.tokenPlaceholder
		}
		return model.isTokenRevealed
			? model.token
			: MCPPresentation.maskedTokenPlaceholder
	}

	var sampleDisplayValue: String {
		model.isSampleConfigurationRevealed
			? model.sampleClientConfiguration
			: model.redactedSampleClientConfiguration
	}

	func applyPort() {
		let submitted = portText
		Task {
			_ = await model.applyPortText(submitted)
			portText = String(model.port)
		}
	}

	func adjustPort(by delta: Int) {
		let target = model.port + delta
		Task {
			_ = await model.setPort(target)
			portText = String(model.port)
		}
	}

	func errorText(_ message: String) -> some View {
		Text(message)
			.font(.caption)
			.foregroundStyle(Color.red)
			.fixedSize(horizontal: false, vertical: true)
	}
}
