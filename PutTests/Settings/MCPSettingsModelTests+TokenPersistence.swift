import Foundation
import Testing

@testable import Put

private enum MCPCredentialSaveError: Error {
	case failed
}

extension MCPSettingsModelTests {
	@Test
	func regenerateTokenFailureKeepsPreviousTokenAndRetryPersistsNewToken()
		async throws
	{
		let store = try MCPTestSupport.makeStore()
		let listener = FakeMCPListener()
		var generated = [
			"synthetic-old-token",
			"synthetic-rejected-token",
			"synthetic-new-token",
		]
		let model = MCPSettingsModel(
			store: store,
			listener: listener,
			pasteboard: FakePasteboard(),
			tokenGenerator: { generated.removeFirst() }
		)
		await model.setEnabled(true)
		#expect(model.token == "synthetic-old-token")
		#expect(try store.mcpToken() == "synthetic-old-token")

		store.injectedSaveFailure = MCPCredentialSaveError.failed
		#expect(model.regenerateToken() == false)
		#expect(model.token == "synthetic-old-token")
		#expect(try store.mcpToken() == "synthetic-old-token")
		let failureMessage = try #require(model.tokenErrorMessage)
		#expect(!failureMessage.isEmpty)
		#expect(!failureMessage.contains("synthetic-old-token"))
		#expect(!failureMessage.contains("synthetic-rejected-token"))
		#expect(model.status == .running(port: 38_917))

		let request = try MCPTestSupport.data(
			MCPTestSupport.requestBody(id: .integer(1), method: "ping")
		)
		#expect(
			await listener.respond(token: "synthetic-old-token", body: request)?
				.statusCode == 200
		)
		#expect(
			await listener.respond(
				token: "synthetic-rejected-token",
				body: request
			)?.statusCode == 401
		)

		#expect(model.regenerateToken() == true)
		#expect(model.token == "synthetic-new-token")
		#expect(try store.mcpToken() == "synthetic-new-token")
		#expect(model.tokenErrorMessage == nil)
		#expect(
			await listener.respond(token: "synthetic-old-token", body: request)?
				.statusCode == 401
		)
		#expect(
			await listener.respond(token: "synthetic-new-token", body: request)?
				.statusCode == 200
		)

		let relaunched = MCPSettingsModel(
			store: store,
			listener: FakeMCPListener(),
			pasteboard: FakePasteboard()
		)
		#expect(relaunched.token == "synthetic-new-token")
		#expect(try store.mcpToken() == "synthetic-new-token")
	}

	@Test func firstTokenCreationFailureStopsStartupAndRetryPersistsAndStarts()
		async throws
	{
		let store = try MCPTestSupport.makeStore()
		try store.setMCPEnabled(true)
		let listener = FakeMCPListener()
		var generated = [
			"synthetic-first-rejected",
			"synthetic-first-retry",
		]
		let model = MCPSettingsModel(
			store: store,
			listener: listener,
			pasteboard: FakePasteboard(),
			tokenGenerator: { generated.removeFirst() }
		)
		#expect(model.isEnabled)
		#expect(model.token.isEmpty)
		store.injectedSaveFailure = MCPCredentialSaveError.failed

		await model.restoreIfNeeded()
		#expect(listener.starts.isEmpty)
		#expect(model.token.isEmpty)
		#expect(try store.mcpToken() == nil)
		let failureMessage = try #require(model.tokenErrorMessage)
		#expect(!failureMessage.isEmpty)
		#expect(!failureMessage.contains("synthetic-first-rejected"))
		#expect(model.status == .off)

		await model.retryTokenCreation()
		#expect(model.token == "synthetic-first-retry")
		#expect(try store.mcpToken() == "synthetic-first-retry")
		#expect(listener.startedPorts == [38_917])
		#expect(model.status == .running(port: 38_917))
		#expect(model.tokenErrorMessage == nil)

		let secondListener = FakeMCPListener()
		let relaunched = MCPSettingsModel(
			store: store,
			listener: secondListener,
			pasteboard: FakePasteboard()
		)
		#expect(relaunched.token == "synthetic-first-retry")
		await relaunched.restoreIfNeeded()
		#expect(secondListener.startedPorts == [38_917])
	}

	@Test func enablingReportsFirstTokenCreationFailureWithoutStarting()
		async throws
	{
		let store = try MCPTestSupport.makeStore()
		let listener = FakeMCPListener()
		var generated = ["synthetic-enable-rejected", "synthetic-enable-retry"]
		let model = MCPSettingsModel(
			store: store,
			listener: listener,
			pasteboard: FakePasteboard(),
			tokenGenerator: { generated.removeFirst() }
		)
		store.injectedSaveFailure = MCPCredentialSaveError.failed

		await model.setEnabled(true)
		#expect(listener.starts.isEmpty)
		#expect(model.token.isEmpty)
		#expect(try store.mcpToken() == nil)
		#expect(model.status == .off)
		let failureMessage = try #require(model.tokenErrorMessage)
		#expect(!failureMessage.contains("synthetic-enable-rejected"))

		await model.retryTokenCreation()
		#expect(model.token == "synthetic-enable-retry")
		#expect(try store.mcpToken() == "synthetic-enable-retry")
		#expect(listener.startedPorts == [38_917])
		#expect(model.status == .running(port: 38_917))
		#expect(model.tokenErrorMessage == nil)
	}
}
