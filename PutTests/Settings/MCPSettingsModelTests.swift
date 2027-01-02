import Foundation
import Testing

@testable import Put

struct MCPSettingsModelTests {
	@Test func defaultsAreOffWithDefaultPortAndDoNotStartListener() async throws
	{
		let store = try MCPTestSupport.makeStore()
		let listener = FakeMCPListener()
		let model = MCPSettingsModel(store: store, listener: listener)

		#expect(!model.isEnabled)
		#expect(model.port == 38_917)
		#expect(model.status == .off)
		#expect(model.token.isEmpty)
		#expect(model.endpoint == "http://127.0.0.1:38917/mcp")
		#expect(
			model.sampleClientConfiguration.contains(
				"\"url\" : \"http://127.0.0.1:38917/mcp\""
			)
		)
		#expect(model.sampleClientConfiguration.contains("Bearer <token>"))
		#expect(listener.starts.isEmpty)

		await model.restoreIfNeeded()
		#expect(!model.isEnabled)
		#expect(model.status == .off)
		#expect(listener.starts.isEmpty)
	}

	@Test func enableStartsListenerGeneratesPersistedTokenAndDisableStops()
		async throws
	{
		let store = try MCPTestSupport.makeStore()
		let listener = FakeMCPListener()
		let model = MCPSettingsModel(
			store: store,
			listener: listener,
			tokenGenerator: { "token-one" }
		)

		await model.setEnabled(true)
		#expect(model.isEnabled)
		#expect(try store.mcpEnabled())
		#expect(model.token == "token-one")
		#expect(try store.mcpToken() == "token-one")
		#expect(listener.startedPorts == [38_917])
		#expect(model.status == .running(port: 38_917))
		#expect(model.status.label == "Running at http://127.0.0.1:38917/mcp")
		#expect(model.endpoint == "http://127.0.0.1:38917/mcp")
		#expect(model.sampleClientConfiguration.contains("Bearer token-one"))
		#expect(model.sampleClientConfiguration.contains("mcpServers"))
		#expect(model.sampleClientConfiguration.contains("\"type\" : \"http\""))

		let initRequest = try MCPTestSupport.data(
			MCPTestSupport.requestBody(id: .integer(1), method: "initialize")
		)
		let authorized = try #require(
			await listener.respond(token: "token-one", body: initRequest)
		)
		#expect(authorized.statusCode == 200)
		let unauthorized = try #require(
			await listener.respond(token: "wrong", body: initRequest)
		)
		#expect(unauthorized.statusCode == 401)

		let stopsBeforeDisable = listener.stopCount
		await model.setEnabled(false)
		#expect(!model.isEnabled)
		#expect(try !store.mcpEnabled())
		#expect(model.status == .off)
		#expect(listener.stopCount > stopsBeforeDisable)
		#expect(model.token == "token-one")
		#expect(try store.mcpToken() == "token-one")
	}

	@Test func persistedEnabledRestoresAtLaunchOnce() async throws {
		let store = try MCPTestSupport.makeStore()
		try store.setMCPEnabled(true)
		try store.setMCPPort(39_000)
		try store.setMCPToken("persisted-token")
		let listener = FakeMCPListener()
		let model = MCPSettingsModel(store: store, listener: listener)

		#expect(model.isEnabled)
		#expect(model.port == 39_000)
		#expect(model.token == "persisted-token")
		#expect(listener.starts.isEmpty)

		await model.restoreIfNeeded()
		#expect(listener.startedPorts == [39_000])
		#expect(model.status == .running(port: 39_000))
		await model.restoreIfNeeded()
		#expect(listener.startedPorts == [39_000])

		let secondStore = try MCPTestSupport.makeStore()
		let secondListener = FakeMCPListener()
		let secondModel = MCPSettingsModel(
			store: secondStore,
			listener: secondListener
		)
		await secondModel.restoreIfNeeded()
		#expect(secondListener.starts.isEmpty)
		#expect(secondModel.status == .off)

		let invalidStore = try MCPTestSupport.makeStore()
		try invalidStore.setMCPEnabled(true)
		try invalidStore.setSetting("not-a-port", forKey: MCPSettingKeys.port)
		try invalidStore.setMCPToken("token")
		let invalidListener = FakeMCPListener()
		let invalidModel = MCPSettingsModel(
			store: invalidStore,
			listener: invalidListener
		)
		#expect(invalidModel.port == MCPServerDefaults.port)
		await invalidModel.restoreIfNeeded()
		#expect(
			invalidListener.startedPorts == [UInt16(MCPServerDefaults.port)]
		)
	}

	@Test func terminationStopsListenerAndKeepsPersistedEnabledPreference()
		async throws
	{
		let store = try MCPTestSupport.makeStore()
		let listener = FakeMCPListener()
		let model = MCPSettingsModel(
			store: store,
			listener: listener,
			tokenGenerator: { "token" }
		)
		await model.setEnabled(true)
		let stopsBefore = listener.stopCount

		model.stopForTermination()
		#expect(listener.stopCount > stopsBefore)
		#expect(model.status == .off)
		#expect(model.isEnabled)
		#expect(try store.mcpEnabled())
	}
}
