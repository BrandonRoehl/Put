import Foundation
import Testing

@testable import Put

struct MCPSettingsModelTests {
    @Test func defaultsAreOffWithDefaultPortAndDoNotStartListener() async throws {
        let store = try MCPTestSupport.makeStore()
        let listener = FakeMCPListener()
        let model = MCPSettingsModel(store: store, listener: listener)

        #expect(!model.isEnabled)
        #expect(model.port == 38_917)
        #expect(model.status == .off)
        #expect(model.token.isEmpty)
        #expect(model.endpoint == "http://127.0.0.1:38917/mcp")
        #expect(
            model.sampleClientConfiguration.contains("\"url\" : \"http://127.0.0.1:38917/mcp\""))
        #expect(model.sampleClientConfiguration.contains("Bearer <token>"))
        #expect(listener.starts.isEmpty)

        await model.restoreIfNeeded()
        #expect(!model.isEnabled)
        #expect(model.status == .off)
        #expect(listener.starts.isEmpty)
    }

    @Test func enableStartsListenerGeneratesPersistedTokenAndDisableStops() async throws {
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
        let secondModel = MCPSettingsModel(store: secondStore, listener: secondListener)
        await secondModel.restoreIfNeeded()
        #expect(secondListener.starts.isEmpty)
        #expect(secondModel.status == .off)

        let invalidStore = try MCPTestSupport.makeStore()
        try invalidStore.setMCPEnabled(true)
        try invalidStore.setSetting("not-a-port", forKey: MCPSettingKeys.port)
        try invalidStore.setMCPToken("token")
        let invalidListener = FakeMCPListener()
        let invalidModel = MCPSettingsModel(store: invalidStore, listener: invalidListener)
        #expect(invalidModel.port == MCPServerDefaults.port)
        await invalidModel.restoreIfNeeded()
        #expect(invalidListener.startedPorts == [UInt16(MCPServerDefaults.port)])
    }

    @Test func portValidationPersistsValidPortsAndRollsBackOnBindFailure() async throws {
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

    @Test func portSettingPersistsWhileDisabledWithoutStartingListener() async throws {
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

    @Test func regenerateTokenPersistsAndInvalidatesExistingClients() async throws {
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
        #expect(await listener.respond(token: "old-token", body: request)?.statusCode == 200)
        #expect(await listener.respond(token: "new-token", body: request)?.statusCode == 401)

        model.regenerateToken()
        #expect(model.token == "new-token")
        #expect(try store.mcpToken() == "new-token")
        #expect(await listener.respond(token: "old-token", body: request)?.statusCode == 401)
        #expect(await listener.respond(token: "new-token", body: request)?.statusCode == 200)
        #expect(model.status == .running(port: 38_917))
    }

    @Test func tokenGeneratorUsesSecureRandomHex() {
        let first = MCPTokenGenerator.randomHex()
        let second = MCPTokenGenerator.randomHex()
        #expect(first.count == 64)
        #expect(first.allSatisfy { $0.isHexDigit })
        #expect(first != second)
    }

    @Test func overlappingDisableCancelsInFlightStartAndIgnoresStaleOutcome() async throws {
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

    @Test func terminationStopsListenerAndKeepsPersistedEnabledPreference() async throws {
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
