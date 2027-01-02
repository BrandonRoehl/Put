import Foundation

extension MCPSettingsModel {
	@discardableResult
	func applyPortText(_ text: String) async -> Bool {
		let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
		guard let value = Int(trimmed) else {
			portErrorMessage =
				"Port must be between \(MCPServerDefaults.minPort) "
				+ "and \(MCPServerDefaults.maxPort)."
			return false
		}
		return await setPort(value)
	}

	@discardableResult
	func setPort(_ newPort: Int) async -> Bool {
		guard MCPPortRules.isValid(newPort) else {
			portErrorMessage =
				"Port must be between \(MCPServerDefaults.minPort) "
				+ "and \(MCPServerDefaults.maxPort)."
			return false
		}
		portErrorMessage = nil
		serverErrorMessage = nil
		guard newPort != port else { return true }
		guard isEnabled else {
			do {
				try store.setMCPPort(newPort)
			} catch {
				serverErrorMessage = "Could not save the MCP port."
				return false
			}
			port = newPort
			status = .off
			return true
		}

		let previous = port
		operationGeneration += 1
		let generation = operationGeneration
		pendingStartTask?.cancel()
		pendingStartTask = nil
		let outcome = await startListener(port: newPort, generation: generation)
		guard generation == operationGeneration else { return false }
		switch outcome {
		case .connected(let boundPort):
			do {
				try store.setMCPPort(newPort)
			} catch {
				port = previous
				try? store.setMCPPort(previous)
				portErrorMessage =
					"Could not save the MCP port. Kept port \(previous)."
				await restorePreviousPort(previous, generation: generation)
				return false
			}
			port = newPort
			status = .running(port: Int(boundPort))
			serverErrorMessage = nil
			return true
		case .cancelled:
			return false
		case .unavailable, .failed:
			port = previous
			try? store.setMCPPort(previous)
			if case .unavailable = outcome {
				portErrorMessage =
					"Port \(newPort) is unavailable. Kept port \(previous)."
			} else {
				portErrorMessage =
					"The server could not start on port \(newPort). Kept port \(previous)."
			}
			await restorePreviousPort(previous, generation: generation)
			return false
		}
	}

	private func restorePreviousPort(_ previous: Int, generation: Int) async {
		let rollbackOutcome = await startListener(
			port: previous,
			generation: generation
		)
		guard generation == operationGeneration else { return }
		switch rollbackOutcome {
		case .connected(let boundPort):
			status = .running(port: Int(boundPort))
		case .unavailable:
			status = .portUnavailable
			serverErrorMessage = "Port \(previous) is unavailable."
		case .failed:
			status = .failed
			serverErrorMessage = "The MCP server could not start."
		case .cancelled:
			break
		}
	}
}
