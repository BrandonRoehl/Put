import Foundation
import Testing

@testable import Put

extension MCPSettingsModelTests {
	@Test func portValidationPersistsValidPortsAndRollsBackOnBindFailure()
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
		#expect(model.port == 38_917)

		#expect(await model.applyPortText("not-a-number") == false)
		#expect(model.port == 38_917)
		#expect(model.portErrorMessage != nil)
		#expect(listener.starts.count == 1)

		#expect(await model.setPort(1023) == false)
		#expect(await model.setPort(65_536) == false)
		#expect(model.port == 38_917)
		#expect(try store.mcpPort() == 38_917)

		#expect(await model.setPort(1024) == true)
		#expect(model.port == 1024)
		#expect(try store.mcpPort() == 1024)
		#expect(model.status == .running(port: 1024))
		#expect(listener.starts.count == 2)
		#expect(model.portErrorMessage == nil)

		listener.failPorts = [40_000]
		#expect(await model.setPort(40_000) == false)
		#expect(model.port == 1024)
		#expect(try store.mcpPort() == 1024)
		#expect(model.status == .running(port: 1024))
		#expect(model.portErrorMessage?.contains("unavailable") == true)
		#expect(listener.startedPorts.contains(40_000))
		#expect(listener.startedPorts.last == 1024)

		listener.failPorts = []
		listener.serverFailedPorts = [40_001]
		#expect(await model.setPort(40_001) == false)
		#expect(model.port == 1024)
		#expect(model.status == .running(port: 1024))
		#expect(model.portErrorMessage?.contains("could not start") == true)

		listener.serverFailedPorts = []
		#expect(await model.setPort(40_002) == true)
		#expect(model.port == 40_002)
		#expect(try store.mcpPort() == 40_002)
		#expect(model.status == .running(port: 40_002))
		#expect(model.portErrorMessage == nil)
	}

	@Test func portSettingPersistsWhileDisabledWithoutStartingListener()
		async throws
	{
		let store = try MCPTestSupport.makeStore()
		let listener = FakeMCPListener()
		let model = MCPSettingsModel(store: store, listener: listener)

		#expect(await model.setPort(41_000) == true)
		#expect(model.port == 41_000)
		#expect(try store.mcpPort() == 41_000)
		#expect(listener.starts.isEmpty)
		#expect(model.status == .off)
		#expect(await model.setPort(80) == false)
		#expect(model.port == 41_000)
	}

	@Test func enableBindFailureReportsPortUnavailableOrFailed() async throws {
		let portStore = try MCPTestSupport.makeStore()
		let portListener = FakeMCPListener()
		portListener.failPorts = [38_917]
		let portModel = MCPSettingsModel(
			store: portStore,
			listener: portListener,
			tokenGenerator: { "token" }
		)
		await portModel.setEnabled(true)
		#expect(portModel.isEnabled)
		#expect(try portStore.mcpEnabled())
		#expect(portModel.status == .portUnavailable)
		#expect(portModel.status.label == "Port unavailable")
		#expect(portModel.serverErrorMessage != nil)

		portListener.failPorts = []
		#expect(await portModel.setPort(39_001) == true)
		#expect(portModel.status == .running(port: 39_001))
		#expect(portModel.serverErrorMessage == nil)

		let failedStore = try MCPTestSupport.makeStore()
		let failedListener = FakeMCPListener()
		failedListener.failure = .serverFailed
		let failedModel = MCPSettingsModel(
			store: failedStore,
			listener: failedListener,
			tokenGenerator: { "token" }
		)
		await failedModel.setEnabled(true)
		#expect(failedModel.status == .failed)
		#expect(failedModel.status.label == "Server failed")
		#expect(failedModel.serverErrorMessage != nil)
		await failedModel.setEnabled(false)
		#expect(failedModel.status == .off)
	}
}
