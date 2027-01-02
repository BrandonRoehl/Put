import Foundation

extension OverlayStore {
	enum ViewportLoadOutcome {
		case loaded([LoadedRegister])
		case cancelled
		case failed
	}

	struct ViewportRequestReuse: Sendable, Equatable {
		let requestID: Int
		let ids: [UUID]
	}

	struct ViewportLoadRequest {
		let id: Int
		let dataGeneration: Int
		let ids: [UUID]
		let task: Task<ViewportLoadOutcome, Never>
	}

	@discardableResult
	func startViewportRequest(
		ids: [UUID],
		dataGeneration: Int,
		loader: any RegisterLoading
	) -> ViewportLoadRequest {
		nextViewportRequestID += 1
		let requestID = nextViewportRequestID
		let task = Task { @MainActor [weak self] in
			let outcome: ViewportLoadOutcome
			do {
				outcome = .loaded(try await loader.loadRegisters(ids: ids))
			} catch is CancellationError {
				outcome = .cancelled
			} catch {
				outcome = Task.isCancelled ? .cancelled : .failed
			}
			self?.finishViewportRequest(id: requestID)
			return outcome
		}
		let request = ViewportLoadRequest(
			id: requestID,
			dataGeneration: dataGeneration,
			ids: ids,
			task: task
		)
		viewportRequests[requestID] = request
		for id in ids {
			inFlightViewportRequests[id] = requestID
		}
		return request
	}

	func cancelAllViewportRequests() {
		for request in viewportRequests.values {
			request.task.cancel()
		}
		viewportRequests.removeAll()
		inFlightViewportRequests.removeAll()
	}

	private func finishViewportRequest(id: Int) {
		guard let request = viewportRequests.removeValue(forKey: id) else {
			return
		}
		for registerID in request.ids
		where inFlightViewportRequests[registerID] == id {
			inFlightViewportRequests.removeValue(forKey: registerID)
		}
	}
}
