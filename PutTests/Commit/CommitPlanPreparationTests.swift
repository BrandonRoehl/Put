import AppKit
import Foundation
import Testing

@testable import Put

struct CommitPlanPreparationTests {
	private let base = CaptureTestSupport.baseTime

	func register(
		id: UUID = UUID(),
		kind: RegisterKind = .text,
		snapshot: PasteboardSnapshot?,
		text: String? = "Clip",
		localMetadata: LocalRegisterMetadata? = nil
	) throws -> RegisterSnapshot {
		RegisterSnapshot(
			id: id,
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: kind,
			text: text,
			snapshotPayload: try snapshot.map { try JSONEncoder().encode($0) },
			localMetadataPayload: try localMetadata.map {
				try JSONEncoder().encode($0)
			},
			isSyncEligible: kind.supportsSync,
			captureTime: base,
			entryTime: base,
			updatedAt: base
		)
	}

	func copiedPlan(
		for register: RegisterSnapshot,
		snapshot: PasteboardSnapshot,
		plainTextOnly: Bool = false
	) -> CommitPlan {
		CommitPlan(
			registerID: register.id,
			pasteboardSnapshot: snapshot,
			isPlainTextOnly: plainTextOnly,
			action: .copyOnly(.copyOnly)
		)
	}

	@Test func preparationRunsOffMainActorThroughAsyncPlannerWitness()
		async throws
	{
		let planner = GatedCommitPlanner()
		let harness = try DirectPasteHarness(planner: planner)
		harness.accessibility.trusted = true
		harness.previousApp.frontmost = true
		let register = try DirectPasteFixture.register()

		let task = harness.commit(register)
		await planner.waitForRequest(0)

		#expect(planner.enteredOnMainThread(at: 0) == false)
		#expect(planner.request(at: 0)?.register.id == register.id)
		#expect(harness.pasteboard.writtenSnapshots.isEmpty)
		#expect(harness.accessibility.isTrustedCalls == 0)
		#expect(harness.previousApp.activateCalls == 0)
		#expect(harness.poster.postCount == 0)
		#expect(harness.presenter.specs.isEmpty)

		planner.finish(
			0,
			with: copiedPlan(for: register, snapshot: .plainText("Clip"))
		)
		await task.value

		#expect(harness.pasteboard.writtenSnapshots == [.plainText("Clip")])
		#expect(harness.pasteboard.writesOnMainThread.allSatisfy { $0 })
		#expect(harness.accessibility.isTrustedOnMainThreads.allSatisfy { $0 })
		#expect(harness.previousApp.activationsOnMainThread.allSatisfy { $0 })
		#expect(harness.poster.postsOnMainThread.allSatisfy { $0 })
		#expect(harness.poster.postCount == 1)
		#expect(harness.presenter.specs.isEmpty)
	}

	@Test
	func accessibilityActivationPostingAndPasteboardWritesStayOnMainActor()
		async throws
	{
		let harness = try DirectPasteHarness()
		harness.accessibility.trusted = true
		harness.previousApp.frontmost = true
		let register = try DirectPasteFixture.register()

		await harness.commit(register).value

		#expect(harness.pasteboard.writesOnMainThread == [true])
		#expect(harness.accessibility.isTrustedOnMainThreads == [true])
		#expect(harness.previousApp.activationsOnMainThread == [true])
		#expect(harness.poster.postsOnMainThread == [true])
		#expect(harness.poster.postCount == 1)

		let promptHarness = try DirectPasteHarness()
		promptHarness.accessibility.trusted = false
		promptHarness.accessibility.promptResult = true
		promptHarness.previousApp.frontmost = true
		await promptHarness.commit(register).value

		#expect(promptHarness.pasteboard.writesOnMainThread == [true])
		#expect(promptHarness.accessibility.isTrustedOnMainThreads == [true])
		#expect(promptHarness.accessibility.promptsOnMainThreads == [true])
		#expect(promptHarness.previousApp.activationsOnMainThread == [true])
		#expect(promptHarness.poster.postsOnMainThread == [true])
	}
}
