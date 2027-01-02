import Foundation
import Observation

/// Owns MCP device-local settings, token lifecycle, status, and server lifecycle.
@Observable
@MainActor
final class MCPSettingsModel {
	var isEnabled: Bool
	var port: Int
	var token: String
	var status: MCPServerStatus = .off
	var portErrorMessage: String?
	var serverErrorMessage: String?

	@ObservationIgnored let store: any PutStore
	@ObservationIgnored let listener: any MCPListening
	@ObservationIgnored let tokenGenerator: () -> String
	@ObservationIgnored private let rpcHandler: MCPJSONRPCHandler
	@ObservationIgnored private let toolService: PutMCPToolService
	@ObservationIgnored var didRestore = false
	@ObservationIgnored var operationGeneration = 0
	@ObservationIgnored var pendingStartTask: Task<MCPStartOutcome, Never>?

	init(
		store: any PutStore,
		listener: (any MCPListening)? = nil,
		access: (any RegisterBinAccessProviding)? = nil,
		tokenGenerator: @escaping () -> String = {
			MCPTokenGenerator.randomHex()
		},
		appVersion: String = MCPAppInfo.version,
		now: @escaping () -> Date = Date.init,
		onStoreMutated: @escaping () -> Void = {}
	) {
		self.store = store
		self.listener = listener ?? MCPLoopbackListener()
		self.tokenGenerator = tokenGenerator
		let toolService = PutMCPToolService(
			store: store,
			access: access ?? LockedRegisterBinAccessProvider(),
			now: now,
			onStoreMutated: onStoreMutated
		)
		self.toolService = toolService
		self.rpcHandler = MCPJSONRPCHandler(
			toolService: toolService,
			appVersion: appVersion
		)
		self.isEnabled = (try? store.mcpEnabled()) ?? false
		self.port = (try? store.mcpPort()) ?? MCPServerDefaults.port
		self.token = (try? store.mcpToken()) ?? ""
		if self.isEnabled == false {
			self.status = .off
		}
	}

	var endpoint: String {
		"http://127.0.0.1:\(port)/mcp"
	}

	var sampleClientConfiguration: String {
		let tokenValue = token.isEmpty ? "<token>" : token
		let configuration: [String: Any] = [
			"mcpServers": [
				"put": [
					"type": "http",
					"url": endpoint,
					"headers": [
						"Authorization": "Bearer \(tokenValue)"
					],
				]
			]
		]
		guard
			let data = try? JSONSerialization.data(
				withJSONObject: configuration,
				options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
			)
		else {
			return "{}"
		}
		return String(decoding: data, as: UTF8.self)
	}

	/// HTTP request seam used by the loopback listener and boundary tests.
	func handleHTTPRequest(_ request: MCPHTTPRequest) async -> MCPHTTPResponse {
		await MCPHTTPRequestProcessor.respond(
			to: request,
			token: token,
			handler: rpcHandler
		)
	}
}
