import Foundation
import Testing

@testable import Put

private enum MCPCredentialSaveError: Error {
	case failed
}

extension MCPSettingsModelTests {
	@Test func sampleConfigurationHasRedactedDisplayAndUsableCopyValue()
		async throws
	{
		let store = try MCPTestSupport.makeStore()
		let listener = FakeMCPListener()
		let model = MCPSettingsModel(
			store: store,
			listener: listener,
			pasteboard: FakePasteboard(),
			tokenGenerator: { "synthetic-token-abc123" }
		)

		#expect(!model.isTokenRevealed)
		#expect(!model.isSampleConfigurationRevealed)
		#expect(
			model.redactedSampleClientConfiguration.contains("Bearer <token>")
		)
		#expect(
			!model.redactedSampleClientConfiguration.contains(
				"synthetic-token-abc123"
			)
		)

		await model.setEnabled(true)
		#expect(
			model.sampleClientConfiguration.contains(
				"Bearer synthetic-token-abc123"
			)
		)
		#expect(
			!model.redactedSampleClientConfiguration.contains(
				"synthetic-token-abc123"
			)
		)
		#expect(
			model.redactedSampleClientConfiguration.contains("Bearer <token>")
		)

		let data = Data(model.sampleClientConfiguration.utf8)
		let root = try #require(
			try JSONSerialization.jsonObject(with: data) as? [String: Any]
		)
		let servers = try #require(root["mcpServers"] as? [String: Any])
		let put = try #require(servers["put"] as? [String: Any])
		#expect(put["type"] as? String == "http")
		#expect(put["url"] as? String == "http://127.0.0.1:38917/mcp")
		let headers = try #require(put["headers"] as? [String: Any])
		#expect(
			headers["Authorization"] as? String
				== "Bearer synthetic-token-abc123"
		)

		model.isTokenRevealed = true
		model.isSampleConfigurationRevealed = true
		model.resetReveals()
		#expect(!model.isTokenRevealed)
		#expect(!model.isSampleConfigurationRevealed)
	}

	@Test func copyActionsWriteExpectedValuesAndTrackOwnWriteCounts()
		async throws
	{
		let store = try MCPTestSupport.makeStore()
		let pasteboard = FakePasteboard()
		var recordedChangeCounts: [Int] = []
		let model = MCPSettingsModel(
			store: store,
			listener: FakeMCPListener(),
			pasteboard: pasteboard,
			recordOwnWrite: { recordedChangeCounts.append($0) },
			tokenGenerator: { "synthetic-token-abc123" }
		)

		#expect(model.copyToken() == false)
		#expect(pasteboard.writtenSnapshots.isEmpty)

		await model.setEnabled(true)
		#expect(model.copyEndpoint() == true)
		let endpointSnapshot = try #require(pasteboard.writtenSnapshots.last)
		#expect(endpointSnapshot.plainTextProjection == model.endpoint)
		#expect(
			!endpointSnapshot.containsType(PasteboardTypeName.transientMarker)
		)

		#expect(model.copyToken() == true)
		let tokenSnapshot = try #require(pasteboard.writtenSnapshots.last)
		#expect(tokenSnapshot.plainTextProjection == "synthetic-token-abc123")
		#expect(tokenSnapshot.containsType(PasteboardTypeName.transientMarker))
		#expect(tokenSnapshot.items.count == 1)

		#expect(model.copyClientConfiguration() == true)
		let configurationSnapshot = try #require(
			pasteboard.writtenSnapshots.last
		)
		#expect(
			configurationSnapshot.plainTextProjection
				== model.sampleClientConfiguration
		)
		#expect(
			configurationSnapshot.containsType(
				PasteboardTypeName.transientMarker
			)
		)
		#expect(
			configurationSnapshot.plainTextProjection?.contains(
				"Bearer synthetic-token-abc123"
			) == true
		)

		#expect(recordedChangeCounts == [1, 2, 3])
		#expect(pasteboard.writtenSnapshots.count == 3)
	}
}
