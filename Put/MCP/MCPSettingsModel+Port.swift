import Foundation

private enum MCPPortCopy {
	static func invalid(attempted: String, effective: Int) -> String {
		"Port \"\(attempted)\" is invalid. Use a port between "
			+ "\(MCPServerDefaults.minPort) and \(MCPServerDefaults.maxPort). "
			+ "Still using port \(effective)."
	}

	static func saveFailed(attempted: Int, effective: Int) -> String {
		"Could not save the MCP port \(attempted). Still using port "
			+ "\(effective)."
	}

	static func unavailable(attempted: Int, effective: Int) -> String {
		"Port \(attempted) is unavailable. Kept port \(effective)."
	}

	static func startFailed(attempted: Int, effective: Int) -> String {
		"The server could not start on port \(attempted). Kept port "
			+ "\(effective)."
	}
}

extension MCPSettingsModel {
	@discardableResult
	func applyPortText(_ text: String) async -> Bool {
		let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
		guard let value = Int(trimmed) else {
			portErrorMessage = MCPPortCopy.invalid(
				attempted: text,
				effective: port
			)
			return false
		}
		return await setPort(value)
	}

	@discardableResult
	func setPort(_ newPort: Int) async -> Bool {
		guard !Task.isCancelled else { return false }
		guard MCPPortRules.isValid(newPort) else {
			portErrorMessage = MCPPortCopy.invalid(
				attempted: String(newPort),
				effective: port
			)
			return false
		}
		portErrorMessage = nil
		guard newPort != port || pendingStartTask != nil else { return true }
		guard isEnabled && !token.isEmpty else {
			do {
				try store.setMCPPort(newPort)
			} catch {
				portErrorMessage = MCPPortCopy.saveFailed(
					attempted: newPort,
					effective: port
				)
				return false
			}
			port = newPort
			status = .off
			return true
		}

		serverErrorMessage = nil
		let previous = port
		operationGeneration += 1
		let generation = operationGeneration
		pendingStartTask?.cancel()
		pendingStartTask = nil
		let outcome = await startListener(port: newPort, generation: generation)
		guard generation == operationGeneration else { return false }
		// The listener has already replaced the old binding. A cancelled editor
		// must restore it unless a newer operation owns the listener.
		guard !Task.isCancelled else {
			await restorePreviousPort(previous, generation: generation)
			return false
		}
		switch outcome {
		case .connected(let boundPort):
			do {
				try store.setMCPPort(newPort)
			} catch {
				port = previous
				try? store.setMCPPort(previous)
				portErrorMessage = MCPPortCopy.saveFailed(
					attempted: newPort,
					effective: previous
				)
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
				portErrorMessage = MCPPortCopy.unavailable(
					attempted: newPort,
					effective: previous
				)
			} else {
				portErrorMessage = MCPPortCopy.startFailed(
					attempted: newPort,
					effective: previous
				)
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
