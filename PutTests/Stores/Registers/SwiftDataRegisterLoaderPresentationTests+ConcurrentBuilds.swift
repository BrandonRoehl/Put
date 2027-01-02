import AppKit
import CoreGraphics
import Foundation
import SwiftData
import Testing

@testable import Put

extension SwiftDataRegisterLoaderPresentationTests {
	@Test
	func
		presentationBuildsRunConcurrentlyWithinFixedBoundAndPreserveRequestedOrder()
		async throws
	{
		let store = try makeStore()
		var saved: [RegisterSnapshot] = []
		for index in 0..<24 {
			saved.append(
				try saveText("Row \(index)", time: Double(index), in: store)
			)
		}
		let requestedIDs = saved.map(\.id).reversed()
		let witness = PresentationBuildWitness(
			blockAllBuilds: true,
			fixedNow: fixedNow
		)
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			makePresentation: witness.build
		)

		let loadTask = Task {
			try await loader.loadRegisters(ids: Array(requestedIDs))
		}
		await waitUntil {
			witness.startedCount
				>= SwiftDataRegisterLoader.maxConcurrentPresentations
		}
		let initialStarted = witness.startedCount
		let loadCount = requestedIDs.count
		witness.releaseAll(count: loadCount)
		let loaded = try await loadTask.value

		#expect(SwiftDataRegisterLoader.maxConcurrentPresentations >= 2)
		#expect(
			initialStarted == SwiftDataRegisterLoader.maxConcurrentPresentations
		)
		#expect(witness.startedCount == loadCount)
		#expect(
			witness.maxConcurrent
				== SwiftDataRegisterLoader.maxConcurrentPresentations
		)
		#expect(witness.observedMainThreadFlags.allSatisfy { !$0 })
		#expect(loaded.map(\.snapshot.id) == Array(requestedIDs))
		#expect(
			loaded.map(\.snapshot.text)
				== (0..<24).reversed().map { "Row \($0)" }
		)
		#expect(
			loaded.allSatisfy { $0.presentation.metadata.kindLabel == "Text" }
		)
	}

	@Test func outOfOrderPresentationCompletionPreservesStableIdentityAndOrder()
		async throws
	{
		let store = try makeStore()
		let saved = try (0..<6).map { index in
			try saveText(
				"Out of order \(index)",
				time: Double(index),
				in: store
			)
		}
		let ids = saved.map(\.id)
		let blockedID = try #require(ids.first)
		let witness = PresentationBuildWitness(
			blockedID: blockedID,
			fixedNow: fixedNow
		)
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			makePresentation: witness.build
		)

		let loadTask = Task {
			try await loader.loadRegisters(ids: ids)
		}
		await waitUntil {
			witness.finishedCount == ids.count - 1
		}
		let finishedBeforeRelease = witness.finishedIDs
		witness.releaseBlockedID()
		let loaded = try await loadTask.value

		#expect(finishedBeforeRelease.count == ids.count - 1)
		#expect(!finishedBeforeRelease.contains(blockedID))
		#expect(witness.finishedIDs.last == blockedID)
		#expect(loaded.map(\.snapshot.id) == ids)
		for (index, actual) in loaded.enumerated() {
			let expected = RegisterCardPresentationBuilder.make(
				register: saved[index],
				missingReferences: [],
				now: fixedNow
			)
			expectSamePresentation(actual, expected)
		}
	}

	@Test
	func cancellationStopsSchedulingNewPresentationsAndDiscardsPartialResults()
		async throws
	{
		let store = try makeStore()
		var saved: [RegisterSnapshot] = []
		for index in 0..<16 {
			saved.append(
				try saveText("Cancel \(index)", time: Double(index), in: store)
			)
		}
		let ids = saved.map(\.id)
		let witness = PresentationBuildWitness(
			blockAllBuilds: true,
			fixedNow: fixedNow
		)
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			makePresentation: witness.build
		)

		let loadTask = Task {
			try await loader.loadRegisters(ids: ids)
		}
		await waitUntil {
			witness.startedCount
				>= SwiftDataRegisterLoader.maxConcurrentPresentations
		}
		let startedBeforeCancel = witness.startedCount
		loadTask.cancel()
		witness.releaseAll(count: ids.count)

		await #expect(throws: CancellationError.self) {
			_ = try await loadTask.value
		}
		#expect(
			startedBeforeCancel
				== SwiftDataRegisterLoader.maxConcurrentPresentations
		)
		#expect(
			witness.startedCount
				== SwiftDataRegisterLoader.maxConcurrentPresentations
		)
		#expect(witness.startedCount < ids.count)
	}
}
