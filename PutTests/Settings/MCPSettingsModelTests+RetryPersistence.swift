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
