import Foundation

@testable import Put

/// Holds selected loader generations and records cooperative cancellation.
actor RegisterGenerationGate {
	private let heldGenerations: Set<Int>?
	private var started: Set<Int> = []
	private var cancelled: Set<Int> = []
	private var startWaiters: [Int: [CheckedContinuation<Void, Never>]] = [:]
	private var releaseWaiters: [Int: CheckedContinuation<Void, Never>] = [:]
	private var cancelWaiters: [Int: [CheckedContinuation<Void, Never>]] = [:]
	private var releasesAll = false

	init(holding heldGenerations: Set<Int>? = nil) {
		self.heldGenerations = heldGenerations
	}

	func hold(_ generation: Int) async {
		started.insert(generation)
		for waiter in startWaiters.removeValue(forKey: generation) ?? [] {
			waiter.resume()
		}
		guard heldGenerations?.contains(generation) ?? true, !releasesAll else {
			return
		}
		await withTaskCancellationHandler {
			await withCheckedContinuation { continuation in
				releaseWaiters[generation] = continuation
			}
		} onCancel: {
			Task { await self.markCancelled(generation) }
		}
	}

	func waitUntilHeld(_ generation: Int) async {
		guard !started.contains(generation) else { return }
		await withCheckedContinuation { continuation in
			startWaiters[generation, default: []].append(continuation)
		}
	}

	func waitUntilCancelled(_ generation: Int) async {
		guard !cancelled.contains(generation) else { return }
		await withCheckedContinuation { continuation in
			cancelWaiters[generation, default: []].append(continuation)
		}
	}

	func release(_ generation: Int) {
		releaseWaiters.removeValue(forKey: generation)?.resume()
	}

	func releaseAll() {
		releasesAll = true
		let waiters = Array(releaseWaiters.values)
		releaseWaiters.removeAll()
		for waiter in waiters {
			waiter.resume()
		}
	}

	private func markCancelled(_ generation: Int) {
		cancelled.insert(generation)
		for waiter in cancelWaiters.removeValue(forKey: generation) ?? [] {
			waiter.resume()
		}
	}
}

/// Releases any still-held gates when a test exits early through a throwing
/// requirement, so failed tests cannot strand loader tasks.
@MainActor
func withGateReleaseOnFailure<T>(
	_ gates: RegisterGenerationGate...,
	operation: () async throws -> T
) async throws -> T {
	do {
		return try await operation()
	} catch {
		for gate in gates {
			await gate.releaseAll()
		}
		throw error
	}
}
