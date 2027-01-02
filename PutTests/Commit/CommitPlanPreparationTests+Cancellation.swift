import AppKit
import Foundation
import Testing

@testable import Put

extension CommitPlanPreparationTests {
	@Test func dismissalDuringPlanPreparationPreventsWriteActivationAndPaste()
		async throws
	{
		let planner = GatedCommitPlanner()
		let harness = try DirectPasteHarness(planner: planner)
		harness.accessibility.trusted = true
		harness.previousApp.frontmost = true
		let register = try DirectPasteFixture.register()

		let task = harness.commit(register)
		await planner.waitForRequest(0)
		harness.coordinator.cancelPendingCommit()
		#expect(task.isCancelled)

		planner.finish(
			0,
			with: copiedPlan(for: register, snapshot: .plainText("Clip"))
		)
		await task.value

		#expect(harness.pasteboard.writtenSnapshots.isEmpty)
		#expect(harness.accessibility.isTrustedCalls == 0)
		#expect(harness.accessibility.promptCalls == 0)
		#expect(harness.previousApp.activateCalls == 0)
		#expect(harness.poster.postCount == 0)
		#expect(harness.presenter.specs.isEmpty)
		#expect(!harness.dismissed)
	}

	@Test func replacementDuringPlanPreparationLetsOnlyLatestPlanWriteAndPost()
		async throws
	{
		let planner = GatedCommitPlanner()
		let harness = try DirectPasteHarness(planner: planner)
		harness.accessibility.trusted = true
		let firstApp = FakePreviousApp()
		firstApp.frontmost = true
		let latestApp = FakePreviousApp()
		latestApp.frontmost = true
		let firstRegister = try DirectPasteFixture.register(
			snapshot: .plainText("First"),
			text: "First"
		)
		let latestRegister = try DirectPasteFixture.register(
			snapshot: .plainText("Second"),
			text: "Second"
		)

		let firstTask = harness.commit(firstRegister, previousApp: firstApp)
		await planner.waitForRequest(0)
		let latestTask = harness.commit(latestRegister, previousApp: latestApp)
		await planner.waitForRequest(1)
		#expect(firstTask.isCancelled)

		planner.finish(
			0,
			with: copiedPlan(for: firstRegister, snapshot: .plainText("First"))
		)
		await firstTask.value
		#expect(harness.pasteboard.writtenSnapshots.isEmpty)
		#expect(firstApp.activateCalls == 0)
		#expect(latestApp.activateCalls == 0)
		#expect(harness.poster.postCount == 0)
		#expect(harness.presenter.specs.isEmpty)

		planner.finish(
			1,
			with: copiedPlan(
				for: latestRegister,
				snapshot: .plainText("Second")
			)
		)
		await latestTask.value
		#expect(harness.pasteboard.writtenSnapshots == [.plainText("Second")])
		#expect(firstApp.activateCalls == 0)
		#expect(latestApp.activateCalls == 1)
		#expect(harness.poster.postCount == 1)
		#expect(harness.presenter.specs.isEmpty)
	}

	@Test func staleCopyOnlyPlanAfterReplacementDoesNotWriteOrToast()
		async throws
	{
		let planner = GatedCommitPlanner()
		let harness = try DirectPasteHarness(planner: planner)
		harness.accessibility.trusted = false
		harness.accessibility.promptResult = false
		let firstRegister = try DirectPasteFixture.register(
			snapshot: .plainText("First"),
			text: "First"
		)
		let latestRegister = try DirectPasteFixture.register(
			snapshot: .plainText("Second"),
			text: "Second"
		)

		let firstTask = harness.commit(firstRegister)
		await planner.waitForRequest(0)
		let latestTask = harness.commit(latestRegister)
		await planner.waitForRequest(1)
		#expect(firstTask.isCancelled)

		planner.finish(
			0,
			with: copiedPlan(for: firstRegister, snapshot: .plainText("First"))
		)
		await firstTask.value
		#expect(harness.pasteboard.writtenSnapshots.isEmpty)
		#expect(harness.presenter.specs.isEmpty)
		#expect(harness.accessibility.isTrustedCalls == 0)

		planner.finish(
			1,
			with: copiedPlan(
				for: latestRegister,
				snapshot: .plainText("Second")
			)
		)
		await latestTask.value
		#expect(harness.pasteboard.writtenSnapshots == [.plainText("Second")])
		#expect(harness.presenter.specs == [.copyOnly])
		#expect(harness.accessibility.isTrustedCalls == 1)
	}
}
