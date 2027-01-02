import Foundation
import Testing

@testable import Put

extension MCPSettingsModelTests {
	@Test func regenerateTokenPersistsAndInvalidatesExistingClients()
		async throws
	{
		let store = try MCPTestSupport.makeStore()
		let listener = FakeMCPListener()
		var generated = ["old-token", "new-token"]
		let model = MCPSettingsModel(
			store: store,
			listener: listener,
			tokenGenerator: {
				generated.removeFirst()
			}
		)
		await model.setEnabled(true)
		#expect(model.token == "old-token")
		let request = try MCPTestSupport.data(
			MCPTestSupport.requestBody(id: .integer(1), method: "ping")
		)
		#expect(
			await listener.respond(token: "old-token", body: request)?
				.statusCode == 200
		)
		#expect(
			await listener.respond(token: "new-token", body: request)?
				.statusCode == 401
		)

		model.regenerateToken()
		#expect(model.token == "new-token")
		#expect(try store.mcpToken() == "new-token")
		#expect(
			await listener.respond(token: "old-token", body: request)?
				.statusCode == 401
		)
		#expect(
			await listener.respond(token: "new-token", body: request)?
				.statusCode == 200
		)
		#expect(model.status == .running(port: 38_917))
	}

	@Test func tokenGeneratorUsesSecureRandomHex() {
		let first = MCPTokenGenerator.randomHex()
		let second = MCPTokenGenerator.randomHex()
		#expect(first.count == 64)
		#expect(first.allSatisfy { $0.isHexDigit })
		#expect(first != second)
	}

	@Test func overlappingDisableCancelsInFlightStartAndIgnoresStaleOutcome()
		async throws
	{
		let store = try MCPTestSupport.makeStore()
		let listener = FakeMCPListener()
		let gate = AsyncSignalGate()
		listener.gate = gate
		let model = MCPSettingsModel(
			store: store,
			listener: listener,
			tokenGenerator: { "token" }
		)

		let enableTask = Task { await model.setEnabled(true) }
		await listener.waitForStartCount(1)
		#expect(model.isEnabled)
		#expect(model.status == .off)

		await model.setEnabled(false)
		#expect(!model.isEnabled)
		#expect(model.status == .off)
		#expect(try !store.mcpEnabled())
		let stopsAfterDisable = listener.stopCount
		#expect(stopsAfterDisable >= 1)

		gate.open()
		await enableTask.value
		#expect(!model.isEnabled)
		#expect(model.status == .off)
		#expect(try !store.mcpEnabled())
	}
}
