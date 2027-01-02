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
		guard ensureToken() else {
			status = .off
			return
		}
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
			tokenErrorMessage = nil
			return
		}
		guard !isEnabled else {
			if status == .off {
				guard ensureToken() else {
					status = .off
					return
				}
				operationGeneration += 1
				let generation = operationGeneration
				await activate(port: port, generation: generation)
			}
			return
		}
		isEnabled = true
		guard ensureToken() else {
			status = .off
			return
		}
		try? store.setMCPEnabled(true)
		operationGeneration += 1
		let generation = operationGeneration
		await activate(port: port, generation: generation)
	}

	/// Persists a replacement bearer token before publishing it. On failure the
	/// previous active token stays in place and the failure is reported.
	@discardableResult
	func regenerateToken() -> Bool {
		let newToken = tokenGenerator()
		let hadActiveToken = !token.isEmpty
		do {
			try store.setMCPToken(newToken)
		} catch {
			tokenErrorMessage =
				hadActiveToken
				? "Could not save the new MCP token. The previous token is still active."
				: "Could not save the MCP token. Retry to continue."
			return false
		}
		token = newToken
		tokenErrorMessage = nil
		return true
	}

	/// Retries first token creation after a persistence failure and starts the
	/// previously enabled server once persistence succeeds.
	func retryTokenCreation() async {
		guard token.isEmpty else { return }
		guard ensureToken() else { return }
		guard isEnabled else { return }
		do {
			try store.setMCPEnabled(true)
		} catch {
			status = .off
			serverErrorMessage =
				"Could not save the MCP server setting. The server stays off."
			return
		}
		operationGeneration += 1
		let generation = operationGeneration
		await activate(port: port, generation: generation)
	}

	/// Stops the listener on application termination without changing the persisted enable state.
	func stopForTermination() {
		operationGeneration += 1
		pendingStartTask?.cancel()
		pendingStartTask = nil
		listener.stop()
		status = .off
	}

	@discardableResult
	private func ensureToken() -> Bool {
		guard token.isEmpty else { return true }
		return regenerateToken()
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
