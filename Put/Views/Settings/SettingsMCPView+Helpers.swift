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
}
