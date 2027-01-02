import Foundation
import Testing

@testable import Put

extension MCPSettingsModelTests {
	@Test func portEditorCoalescesSubmitAndBlurForSameRevision() async throws {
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
		let editor = MCPSettingsPortEditor(model: model)
		editor.setDraft("40000")

		let submission = editor.submit()
		await listener.waitForStartCount(2)
		#expect(editor.endEditing() == nil)
		gate.open()
		await submission?.value

		#expect(listener.startedPorts == [38_917, 40_000])
		#expect(try store.mcpPort() == 40_000)
		#expect(model.port == 40_000)
		#expect(model.status == .running(port: 40_000))
		#expect(model.endpoint == "http://127.0.0.1:40000/mcp")
		#expect(editor.draft == "40000")
		#expect(model.portErrorMessage == nil)
	}

	@Test func portEditorKeepsNewerDraftWhenRestartCompletes() async throws {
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
		let editor = MCPSettingsPortEditor(model: model)
		editor.setDraft("40000")

		let submission = editor.submit()
		await listener.waitForStartCount(2)
		editor.setDraft("40001")
		gate.open()
		await submission?.value
		editor.modelPortChanged()

		#expect(listener.startedPorts == [38_917, 40_000])
		#expect(model.port == 40_000)
		#expect(try store.mcpPort() == 40_000)
		#expect(model.status == .running(port: 40_000))
		#expect(model.endpoint == "http://127.0.0.1:40000/mcp")
		#expect(editor.draft == "40001")
		#expect(
			model.sampleClientConfiguration.contains(
				"http://127.0.0.1:40000/mcp"
			)
		)
	}

	@Test func portEditorRapidStepsDeriveFromLatestValidDraft()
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
		let editor = MCPSettingsPortEditor(model: model)
		editor.setDraft("40000")

		let first = editor.step(by: 1)
		await listener.waitForStartCount(2)
		let second = editor.step(by: 1)
		await listener.waitForStartCount(3)
		gate.open()
		await first?.value
		await second?.value

		#expect(listener.startedPorts == [38_917, 40_001, 40_002])
		#expect(model.port == 40_002)
		#expect(try store.mcpPort() == 40_002)
		#expect(model.status == .running(port: 40_002))
		#expect(model.endpoint == "http://127.0.0.1:40002/mcp")
		#expect(editor.draft == "40002")
		#expect(model.portErrorMessage == nil)
	}

	@Test func portEditorStepFallsBackToEffectivePortForInvalidDraft()
		async throws
	{
		let store = try MCPTestSupport.makeStore()
		let listener = FakeMCPListener()
		let model = MCPSettingsModel(store: store, listener: listener)
		let editor = MCPSettingsPortEditor(model: model)

		editor.setDraft("40000")
		#expect(editor.stepperAccessibilityValue == "40000")
		editor.setDraft("not-a-port")
		#expect(editor.stepperAccessibilityValue == "38917")
		let submission = editor.step(by: 1)
		await submission?.value

		#expect(editor.draft == "38918")
		#expect(model.port == 38_918)
		#expect(try store.mcpPort() == 38_918)
		#expect(model.portErrorMessage == nil)
		#expect(listener.starts.isEmpty)
	}

	@Test func disablingDuringPortStartDiscardsResultAndRetainsDraft()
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
		let editor = MCPSettingsPortEditor(model: model)
		editor.setDraft("40000")

		let submission = editor.submit()
		await listener.waitForStartCount(2)
		await model.setEnabled(false)
		editor.invalidatePendingUpdates()
		gate.open()
		await submission?.value

		#expect(!model.isEnabled)
		#expect(try !store.mcpEnabled())
		#expect(model.status == .off)
		#expect(model.port == 38_917)
		#expect(try store.mcpPort() == 38_917)
		#expect(model.endpoint == "http://127.0.0.1:38917/mcp")
		#expect(listener.startedPorts == [38_917, 40_000])
		#expect(editor.draft == "40000")
	}

	@Test func portEditorRetainsDraftAfterDisableWithoutExplicitInvalidation()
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
		let editor = MCPSettingsPortEditor(model: model)
		editor.setDraft("40000")

		let submission = editor.submit()
		await listener.waitForStartCount(2)
		await model.setEnabled(false)
		gate.open()
		await submission?.value

		#expect(model.port == 38_917)
		#expect(try store.mcpPort() == 38_917)
		#expect(!model.isEnabled)
		#expect(listener.startedPorts == [38_917, 40_000])
		#expect(editor.draft == "40000")
	}
}
