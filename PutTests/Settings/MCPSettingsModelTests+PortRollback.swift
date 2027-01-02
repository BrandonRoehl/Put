import Foundation
import Testing

@testable import Put

private enum MCPPortSaveError: Error {
	case failed
}

extension MCPSettingsModelTests {
	@Test func overlappingPortSubmissionsKeepLatestAndConsistentState()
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
		let gate = AsyncSignalGate()
		listener.gate = gate

		let first = Task { await model.setPort(40_000) }
		await listener.waitForStartCount(2)
		let second = Task { await model.setPort(40_001) }
		await listener.waitForStartCount(3)
		gate.open()
		let firstResult = await first.value
		let secondResult = await second.value

		#expect(firstResult == false)
		#expect(secondResult == true)
		#expect(listener.startedPorts == [38_917, 40_000, 40_001])
		#expect(model.port == 40_001)
		#expect(try store.mcpPort() == 40_001)
		#expect(model.status == .running(port: 40_001))
		#expect(model.endpoint == "http://127.0.0.1:40001/mcp")
		#expect(
			model.sampleClientConfiguration.contains(
				"http://127.0.0.1:40001/mcp"
			)
		)
		#expect(!model.sampleClientConfiguration.contains(":40000/"))
		#expect(model.portErrorMessage == nil)
	}

	@Test func disablingDuringPortStartKeepsPreviousPortAndStopsListener()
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
		let gate = AsyncSignalGate()
		listener.gate = gate

		let submission = Task { await model.setPort(40_000) }
		await listener.waitForStartCount(2)
		await model.setEnabled(false)
		gate.open()
		let result = await submission.value

		#expect(result == false)
		#expect(!model.isEnabled)
		#expect(model.status == .off)
		#expect(model.port == 38_917)
		#expect(try store.mcpPort() == 38_917)
		#expect(model.endpoint == "http://127.0.0.1:38917/mcp")
		#expect(listener.startedPorts == [38_917, 40_000])
	}

	@Test func portErrorsIdentifyAttemptedAndEffectivePortsAndRollBack()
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

		#expect(await model.applyPortText("not-a-port") == false)
		let invalidMessage = try #require(model.portErrorMessage)
		#expect(invalidMessage.contains("not-a-port"))
		#expect(invalidMessage.contains("38917"))
		#expect(model.port == 38_917)
		#expect(model.endpoint == "http://127.0.0.1:38917/mcp")
		#expect(model.status == .running(port: 38_917))
		#expect(try store.mcpPort() == 38_917)

		listener.failPorts = [40_000]
		#expect(await model.setPort(40_000) == false)
		let unavailableMessage = try #require(model.portErrorMessage)
		#expect(unavailableMessage.contains("40000"))
		#expect(unavailableMessage.contains("38917"))
		#expect(model.port == 38_917)
		#expect(model.endpoint == "http://127.0.0.1:38917/mcp")
		#expect(model.status == .running(port: 38_917))
		#expect(try store.mcpPort() == 38_917)
		#expect(
			model.sampleClientConfiguration.contains(
				"http://127.0.0.1:38917/mcp"
			)
		)
		#expect(!model.sampleClientConfiguration.contains(":40000/"))

		store.injectedSaveFailure = MCPPortSaveError.failed
		#expect(await model.setPort(40_001) == false)
		let saveMessage = try #require(model.portErrorMessage)
		#expect(saveMessage.contains("40001"))
		#expect(saveMessage.contains("38917"))
		#expect(model.port == 38_917)
		#expect(model.endpoint == "http://127.0.0.1:38917/mcp")
		#expect(model.status == .running(port: 38_917))
		#expect(try store.mcpPort() == 38_917)
		#expect(listener.startedPorts.last == 38_917)

		await model.setEnabled(false)
		store.injectedSaveFailure = MCPPortSaveError.failed
		#expect(await model.setPort(40_002) == false)
		let disabledMessage = try #require(model.portErrorMessage)
		#expect(disabledMessage.contains("40002"))
		#expect(disabledMessage.contains("38917"))
		#expect(model.port == 38_917)
		#expect(model.endpoint == "http://127.0.0.1:38917/mcp")
		#expect(model.status == .off)
		#expect(try store.mcpPort() == 38_917)
	}
}

extension MCPSettingsModelTests {
	@Test(arguments: [true, false])
	func dismissedPortEditRestoresListener(bindFails: Bool) async throws {
		let store = try MCPTestSupport.makeStore()
		let listener = FakeMCPListener()
		let model = MCPSettingsModel(
			store: store,
			listener: listener,
			tokenGenerator: { "fixture" }
		)
		await model.setEnabled(true)
		if bindFails { listener.failPorts = [40_000] }
		let gate = AsyncSignalGate()
		listener.gate = gate
		let editor = MCPSettingsPortEditor(model: model)
		editor.setDraft("40000")
		let submission = try #require(editor.submit())
		await listener.waitForStartCount(2)
		editor.invalidatePendingUpdates()
		gate.open()
		await submission.value
		#expect(listener.startedPorts == [38_917, 40_000, 38_917])
		#expect(model.status == .running(port: 38_917))
		#expect(model.port == 38_917)
		#expect(try store.mcpPort() == 38_917)
	}
}
