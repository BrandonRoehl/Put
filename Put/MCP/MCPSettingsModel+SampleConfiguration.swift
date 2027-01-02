import Foundation

extension MCPSettingsModel {
	/// Masked display value for the sample client configuration.
	var redactedSampleClientConfiguration: String {
		Self.renderClientConfiguration(endpoint: endpoint, token: nil)
	}

	/// Usable copy value for the sample client configuration.
	var sampleClientConfiguration: String {
		Self.renderClientConfiguration(
			endpoint: endpoint,
			token: token.isEmpty ? nil : token
		)
	}

	/// Clears deliberate secret reveals when leaving the pane or closing Settings.
	func resetReveals() {
		isTokenRevealed = false
		isSampleConfigurationRevealed = false
	}

	private static func renderClientConfiguration(
		endpoint: String,
		token: String?
	) -> String {
		let tokenValue = token ?? "<token>"
		let configuration: [String: Any] = [
			"mcpServers": [
				"put": [
					"type": "http",
					"url": endpoint,
					"headers": [
						"Authorization": "Bearer \(tokenValue)"
					],
				]
			]
		]
		guard
			let data = try? JSONSerialization.data(
				withJSONObject: configuration,
				options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
			)
		else {
			return "{}"
		}
		return String(decoding: data, as: UTF8.self)
	}
}
