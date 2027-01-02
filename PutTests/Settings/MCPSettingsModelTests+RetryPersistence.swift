import Foundation
import Testing

@testable import Put

private enum MCPRetryEnableError: Error {
	case failed
}

extension MCPSettingsModelTests {
	@Test
	func retryTokenCreationReportsEnablePersistenceFailureAndStaysOff()
		async throws
	{
		let store = try MCPTestSupport.makeStore()
		let listener = FakeMCPListener()
		var generated = [
			"synthetic-rejected-token",
			"synthetic-retry-token",
		]
		let model = MCPSettingsModel(
			store: store,
			listener: listener,
			pasteboard: FakePasteboard(),
			tokenGenerator: { generated.removeFirst() }
		)
		store.injectedSaveFailure = MCPRetryEnableError.failed
		await model.setEnabled(true)
		#expect(model.token.isEmpty)
		#expect(listener.starts.isEmpty)
		#expect(model.status == .off)

		var saves = 0
		store.saveObserver = {
			saves += 1
			if saves == 2 {
				store.injectedSaveFailure = MCPRetryEnableError.failed
			}
		}
		await model.retryTokenCreation()

		#expect(model.token == "synthetic-retry-token")
		#expect(try store.mcpToken() == "synthetic-retry-token")
		#expect(try !store.mcpEnabled())
		#expect(listener.starts.isEmpty)
		#expect(model.status == .off)
		#expect(model.serverErrorMessage != nil)
		#expect(model.serverErrorMessage?.contains("synthetic") == false)
	}
}

extension MCPSettingsModelTests {
	@Test func enableFailureWithExistingTokenCannotStartViaPortEdit()
		async throws
	{
		let store = try MCPTestSupport.makeStore()
		try store.setMCPToken("fixture")
		let listener = FakeMCPListener()
		let model = MCPSettingsModel(store: store, listener: listener)
		store.injectedSaveFailure = MCPRetryEnableError.failed
		await model.setEnabled(true)
		#expect(!model.isEnabled)
		#expect(model.serverErrorMessage != nil)
		#expect(await model.setPort(40_000))
		#expect(listener.starts.isEmpty)
		await model.setEnabled(true)
		#expect(listener.startedPorts == [40_000])
		store.injectedSaveFailure = MCPRetryEnableError.failed
		await model.setEnabled(false)
		#expect(!model.isEnabled)
		#expect(model.status == .off)
		#expect(model.serverErrorMessage != nil)
		#expect(try store.mcpEnabled())
	}

	@Test func portChangeWhileTokenCreationFailedWaitsForRetry() async throws {
		let store = try MCPTestSupport.makeStore()
		let listener = FakeMCPListener()
		let model = MCPSettingsModel(
			store: store,
			listener: listener,
			tokenGenerator: { "fixture" }
		)
		store.injectedSaveFailure = MCPRetryEnableError.failed
		await model.setEnabled(true)
		#expect(await model.setPort(40_001))
		#expect(listener.starts.isEmpty)
		await model.retryTokenCreation()
		#expect(listener.startedPorts == [40_001])
	}
}
