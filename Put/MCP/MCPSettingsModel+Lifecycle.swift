import Foundation

extension MCPSettingsModel {
	/// Restores a persisted ON server once at launch without starting when OFF.
	func restoreIfNeeded() async {
		guard !didRestore else { return }
		didRestore = true
		guard isEnabled else {
			status = .off
			return
		}
		ensureToken()
		operationGeneration += 1
		let generation = operationGeneration
		await activate(port: port, generation: generation)
	}

	func setEnabled(_ enabled: Bool) async {
		didRestore = true
		if !enabled {
			operationGeneration += 1
			pendingStartTask?.cancel()
			pendingStartTask = nil
			isEnabled = false
			try? store.setMCPEnabled(false)
			listener.stop()
			status = .off
			portErrorMessage = nil
			serverErrorMessage = nil
			return
		}
		guard !isEnabled else {
			if status == .off {
				operationGeneration += 1
				let generation = operationGeneration
				ensureToken()
				await activate(port: port, generation: generation)
			}
			return
		}
		isEnabled = true
		try? store.setMCPEnabled(true)
		ensureToken()
		operationGeneration += 1
		let generation = operationGeneration
		await activate(port: port, generation: generation)
	}

	/// Replaces the bearer token immediately; existing clients are rejected on the next request.
	func regenerateToken() {
		let newToken = tokenGenerator()
		token = newToken
		try? store.setMCPToken(newToken)
	}

	/// Stops the listener on application termination without changing the persisted enable state.
	func stopForTermination() {
		operationGeneration += 1
		pendingStartTask?.cancel()
		pendingStartTask = nil
		listener.stop()
		status = .off
	}

	private func ensureToken() {
		guard token.isEmpty else { return }
		regenerateToken()
	}

	private func activate(port: Int, generation: Int) async {
		let outcome = await startListener(port: port, generation: generation)
		guard generation == operationGeneration else { return }
		switch outcome {
		case .connected(let boundPort):
			status = .running(port: Int(boundPort))
			serverErrorMessage = nil
		case .unavailable:
			status = .portUnavailable
			serverErrorMessage = "Port \(port) is unavailable."
		case .failed:
			status = .failed
			serverErrorMessage = "The MCP server could not start."
		case .cancelled:
			break
		}
	}

	func startListener(port: Int, generation: Int) async
		-> MCPStartOutcome
	{
		listener.stop()
		let listener = self.listener
		let onRequest: @MainActor (MCPHTTPRequest) async -> MCPHTTPResponse = {
			[weak self] request in
			guard let self else {
				return MCPHTTPResponse.text("Service Unavailable", status: 503)
			}
			return await self.handleHTTPRequest(request)
		}
		let task = Task { @MainActor in
			do {
				let boundPort = try await listener.start(
					port: UInt16(port),
					onRequest: onRequest
				)
				return MCPStartOutcome.connected(boundPort: boundPort)
			} catch is CancellationError {
				return MCPStartOutcome.cancelled
			} catch let error as MCPListenerError {
				switch error {
				case .portUnavailable:
					return MCPStartOutcome.unavailable
				case .serverFailed:
					return MCPStartOutcome.failed
				}
			} catch {
				return MCPStartOutcome.failed
			}
		}
		pendingStartTask = task
		let outcome = await task.value
		if generation == operationGeneration {
			pendingStartTask = nil
		}
		return outcome
	}
}
