import Foundation
import SwiftData
import Testing

@testable import Put

extension SwiftDataRegisterLoaderCancellationTests {
	@Test func cancelledDuringFileCheckThrowsBeforeBuildingPresentation()
		async throws
	{
		let store = try makeStore()
		let first = try saveText("First", time: 2, in: store)
		let second = try saveText("Second", time: 1, in: store)
		let checker = CancellingFileReferenceChecker(cancelOnCall: 1)
		let recorder = PresentationBuilderRecorder()
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			fileReferences: checker,
			makePresentation: recorder.build
		)

		await #expect(throws: CancellationError.self) {
			_ = try await Task {
				try await loader.loadRegisters(ids: [first.id, second.id])
			}.value
		}
		#expect(checker.callCount == 1)
		#expect(recorder.callCount == 0)

		let singleChecker = CancellingFileReferenceChecker(cancelOnCall: 1)
		let singleRecorder = PresentationBuilderRecorder()
		let singleLoader = SwiftDataRegisterLoader(
			container: store.container,
			fileReferences: singleChecker,
			makePresentation: singleRecorder.build
		)
		let snapshot = try #require(
			try await Task {
				try await singleLoader.loadSnapshot(id: first.id)
			}.value
		)
		#expect(snapshot.id == first.id)
		#expect(singleChecker.callCount == 0)
		#expect(singleRecorder.callCount == 0)
	}

	@Test
	func
		cancelledDuringPresentationChecksBeforeSchedulingMoreAndDiscardsResults()
		async throws
	{
		let store = try makeStore()
		var registers: [RegisterSnapshot] = []
		for index in 0..<8 {
			registers.append(
				try saveText("Item \(index)", time: Double(index), in: store)
			)
		}
		let checker = CancellingFileReferenceChecker()
		let recorder = PresentationBuilderRecorder(cancelOnCall: 1)
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			fileReferences: checker,
			makePresentation: recorder.build
		)

		await #expect(throws: CancellationError.self) {
			_ = try await Task {
				try await loader.loadRegisters(ids: registers.map(\.id))
			}.value
		}
		// All snapshots and file checks complete serially before any presentation
		// child starts; self-cancellation then discards the partial batch instead
		// of returning results.
		#expect(checker.callCount == registers.count)
		#expect(recorder.callCount >= 1)
	}

	@Test func cancelledDuringCommitFileCheckRefusesCommit() async throws {
		let store = try makeStore()
		let register = try saveText("Commit", time: 1, in: store)
		let checker = CancellingFileReferenceChecker()
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			fileReferences: checker
		)
		let snapshot = try #require(
			try await loader.loadSnapshot(id: register.id)
		)

		let cancellingChecker = CancellingFileReferenceChecker(cancelOnCall: 1)
		let cancellingLoader = SwiftDataRegisterLoader(
			container: store.container,
			fileReferences: cancellingChecker
		)
		let canCommit = await Task {
			await cancellingLoader.canCommit(snapshot)
		}.value

		#expect(!canCommit)
		#expect(cancellingChecker.callCount == 1)
	}
}
