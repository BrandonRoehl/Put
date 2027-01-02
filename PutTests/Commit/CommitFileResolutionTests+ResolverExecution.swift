import Foundation
import Testing

@testable import Put

extension CommitFileResolutionTests {
	@Test func trackedFileResolutionWritesValidatesAndPostsOnMainActor()
		async throws
	{
		let harness = try DirectPasteHarness()
		harness.accessibility.trusted = true
		harness.previousApp.frontmost = true
		let register = try trackedRegister(
			originalURL: URL(fileURLWithPath: "/tmp/original.txt")
		)
		let resolved = mixedResolvedSnapshot(
			url: URL(fileURLWithPath: "/tmp/resolved.txt")
		)
		let resolver = FakeCommitFileResolver(gate: true)

		let task = harness.commit(register, fileReferences: resolver)
		await resolver.waitForRequest(0)

		#expect(resolver.enteredOnMainThread == [false])
		#expect(harness.pasteboard.writtenSnapshots.isEmpty)
		#expect(harness.accessibility.isTrustedCalls == 0)
		#expect(harness.previousApp.activateCalls == 0)
		#expect(harness.poster.postCount == 0)
		#expect(harness.presenter.specs.isEmpty)

		resolver.finish(0, with: resolved)
		await task.value

		#expect(harness.pasteboard.writtenSnapshots == [resolved])
		#expect(harness.pasteboard.writesOnMainThread == [true])
		#expect(harness.accessibility.isTrustedOnMainThreads == [true])
		#expect(harness.previousApp.activationsOnMainThread == [true])
		#expect(harness.poster.postsOnMainThread == [true])
		#expect(harness.poster.postCount == 1)
		#expect(harness.presenter.specs.isEmpty)
		#expect(harness.dismissed)
	}

	@Test func dismissalDuringFileResolutionIsSilentAndPreventsAllSideEffects()
		async throws
	{
		let harness = try DirectPasteHarness()
		harness.accessibility.trusted = true
		harness.previousApp.frontmost = true
		let register = try trackedRegister(
			originalURL: URL(fileURLWithPath: "/tmp/original.txt")
		)
		let resolved = mixedResolvedSnapshot(
			url: URL(fileURLWithPath: "/tmp/resolved.txt")
		)
		let resolver = FakeCommitFileResolver(gate: true)

		let task = harness.commit(register, fileReferences: resolver)
		await resolver.waitForRequest(0)
		#expect(resolver.enteredOnMainThread == [false])

		harness.coordinator.cancelPendingCommit()
		#expect(task.isCancelled)

		resolver.finish(0, with: resolved)
		await task.value

		#expect(harness.pasteboard.writtenSnapshots.isEmpty)
		#expect(harness.accessibility.isTrustedCalls == 0)
		#expect(harness.accessibility.promptCalls == 0)
		#expect(harness.previousApp.activateCalls == 0)
		#expect(harness.poster.postCount == 0)
		#expect(harness.presenter.specs.isEmpty)
		#expect(!harness.dismissed)
	}

	@Test
	func replacementDuringFileResolutionLetsOnlyLatestSnapshotWriteAndPost()
		async throws
	{
		let harness = try DirectPasteHarness()
		harness.accessibility.trusted = true
		let firstApp = FakePreviousApp()
		firstApp.frontmost = true
		let latestApp = FakePreviousApp()
		latestApp.frontmost = true
		let firstRegister = try trackedRegister(
			originalURL: URL(fileURLWithPath: "/tmp/first.txt")
		)
		let latestRegister = try trackedRegister(
			originalURL: URL(fileURLWithPath: "/tmp/latest.txt")
		)
		let firstResolved = mixedResolvedSnapshot(
			url: URL(fileURLWithPath: "/tmp/first-resolved.txt")
		)
		let latestResolved = mixedResolvedSnapshot(
			url: URL(fileURLWithPath: "/tmp/latest-resolved.txt")
		)
		let resolver = FakeCommitFileResolver(gate: true)

		let firstTask = harness.commit(
			firstRegister,
			fileReferences: resolver,
			previousApp: firstApp
		)
		await resolver.waitForRequest(0)
		let latestTask = harness.commit(
			latestRegister,
			fileReferences: resolver,
			previousApp: latestApp
		)
		await resolver.waitForRequest(1)
		#expect(firstTask.isCancelled)
		#expect(resolver.enteredOnMainThread == [false, false])

		resolver.finish(0, with: firstResolved)
		await firstTask.value
		#expect(harness.pasteboard.writtenSnapshots.isEmpty)
		#expect(firstApp.activateCalls == 0)
		#expect(latestApp.activateCalls == 0)
		#expect(harness.poster.postCount == 0)
		#expect(harness.presenter.specs.isEmpty)

		resolver.finish(1, with: latestResolved)
		await latestTask.value
		#expect(harness.pasteboard.writtenSnapshots == [latestResolved])
		#expect(harness.pasteboard.writesOnMainThread == [true])
		#expect(firstApp.activateCalls == 0)
		#expect(latestApp.activateCalls == 1)
		#expect(harness.poster.postCount == 1)
		#expect(harness.presenter.specs.isEmpty)
	}

	@Test func missingOrUnresolvedFilesBlockCommitBeforeExecutorSideEffects()
		async throws
	{
		let harness = try DirectPasteHarness()
		harness.accessibility.trusted = true
		harness.previousApp.frontmost = true
		let register = try trackedRegister(
			originalURL: URL(fileURLWithPath: "/tmp/gone.txt")
		)
		let resolver = FakeCommitFileResolver(result: nil)

		await harness.commit(register, fileReferences: resolver).value

		#expect(resolver.requests == [register])
		#expect(resolver.enteredOnMainThread == [false])
		#expect(harness.pasteboard.writtenSnapshots.isEmpty)
		#expect(harness.accessibility.isTrustedCalls == 0)
		#expect(harness.previousApp.activateCalls == 0)
		#expect(harness.poster.postCount == 0)
		#expect(harness.presenter.specs.isEmpty)
		#expect(!harness.dismissed)
	}
}
