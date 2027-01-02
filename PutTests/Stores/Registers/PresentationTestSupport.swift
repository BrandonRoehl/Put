import AppKit
import CoreGraphics
import Foundation
import SwiftData
import Testing

@testable import Put

/// `@unchecked Sendable`: counters and event lists are lock-guarded; the semaphore
/// gates are only used to hold synchronous presentation builds at deterministic
/// test suspension points, and listeners are immutable after initialization.
nonisolated final class PresentationBuildWitness: @unchecked Sendable {
	private let lock = NSLock()
	private var active = 0
	private var maxActive = 0
	private var started: [UUID] = []
	private var finished: [UUID] = []
	private var mainThreadFlags: [Bool] = []
	private let allBuildsGate: DispatchSemaphore?
	private let blockedID: UUID?
	private let blockedIDGate: DispatchSemaphore?
	private let eventLog: PresentationEventLog?
	private let fixedNow: Date?

	init(
		blockAllBuilds: Bool = false,
		blockedID: UUID? = nil,
		eventLog: PresentationEventLog? = nil,
		fixedNow: Date? = nil
	) {
		self.allBuildsGate = blockAllBuilds ? DispatchSemaphore(value: 0) : nil
		self.blockedID = blockedID
		self.blockedIDGate =
			blockedID == nil ? nil : DispatchSemaphore(value: 0)
		self.eventLog = eventLog
		self.fixedNow = fixedNow
	}

	var startedCount: Int {
		lock.lock()
		defer { lock.unlock() }
		return started.count
	}

	var finishedCount: Int {
		lock.lock()
		defer { lock.unlock() }
		return finished.count
	}

	var maxConcurrent: Int {
		lock.lock()
		defer { lock.unlock() }
		return maxActive
	}

	var startedIDs: [UUID] {
		lock.lock()
		defer { lock.unlock() }
		return started
	}

	var finishedIDs: [UUID] {
		lock.lock()
		defer { lock.unlock() }
		return finished
	}

	var observedMainThreadFlags: [Bool] {
		lock.lock()
		defer { lock.unlock() }
		return mainThreadFlags
	}

	func releaseAll(count: Int) {
		for _ in 0..<count {
			allBuildsGate?.signal()
		}
	}

	func releaseBlockedID() {
		blockedIDGate?.signal()
	}

	@Sendable func build(
		register: RegisterSnapshot,
		missingReferences: [MissingFileReference]
	) -> LoadedRegister {
		lock.lock()
		active += 1
		maxActive = max(maxActive, active)
		started.append(register.id)
		mainThreadFlags.append(Thread.isMainThread)
		lock.unlock()

		eventLog?.record("build:\(register.id.uuidString)")

		if allBuildsGate != nil {
			allBuildsGate?.wait()
		}
		if let blockedID, register.id == blockedID {
			blockedIDGate?.wait()
		}

		let loaded =
			if let fixedNow {
				RegisterCardPresentationBuilder.make(
					register: register,
					missingReferences: missingReferences,
					now: fixedNow
				)
			} else {
				RegisterCardPresentationBuilder.make(
					register: register,
					missingReferences: missingReferences
				)
			}

		lock.lock()
		active -= 1
		finished.append(register.id)
		lock.unlock()
		return loaded
	}
}

/// `@unchecked Sendable`: the event list is append-only behind a lock.
nonisolated final class PresentationEventLog: @unchecked Sendable {
	private let lock = NSLock()
	private var recorded: [String] = []

	func record(_ event: String) {
		lock.lock()
		recorded.append(event)
		lock.unlock()
	}

	var events: [String] {
		lock.lock()
		defer { lock.unlock() }
		return recorded
	}
}

/// `@unchecked Sendable`: call count is lock-guarded and cancellation is requested on
/// the calling task, matching the production file-reference adapter's serial use.
nonisolated final class PresentationFileCheckWitness: MissingReferenceChecking,
	@unchecked Sendable
{
	private let lock = NSLock()
	private var count = 0
	private let cancelOnCall: Int?
	private let eventLog: PresentationEventLog?

	init(cancelOnCall: Int? = nil, eventLog: PresentationEventLog? = nil) {
		self.cancelOnCall = cancelOnCall
		self.eventLog = eventLog
	}

	var callCount: Int {
		lock.lock()
		defer { lock.unlock() }
		return count
	}

	func missingReferences(for register: RegisterSnapshot)
		-> [MissingFileReference]
	{
		lock.lock()
		count += 1
		let current = count
		lock.unlock()

		eventLog?.record("file:\(register.id.uuidString)")
		if cancelOnCall == current {
			withUnsafeCurrentTask { $0?.cancel() }
		}
		return []
	}
}
