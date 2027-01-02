import Foundation
import Testing

@testable import Put

extension FileStorageModeTests {
	@Test func fileSnapshotCoalescingUsesFullEqualityWithoutExtraCopies()
		async throws
	{
		let root = try FileTestFixtures.makeTempDirectory()
		let a = try FileTestFixtures.writeFile("a.txt", in: root)
		let b = try FileTestFixtures.writeFile("b.txt", in: root)
		let harness = try FileCaptureHarness(storageMode: .storeCopies)
		let snapshot = FileTestFixtures.snapshot(files: [a, b])

		let firstID = try #require(
			(await harness.copySnapshot(snapshot))?.registerID
		)
		#expect(harness.managedChildren.count == 1)
		let coalesced = await harness.copySnapshot(
			snapshot,
			at: CaptureTestSupport.baseTime.addingTimeInterval(10)
		)
		#expect(coalesced == .coalesced(firstID))
		#expect(try harness.store.registers().count == 1)
		#expect(harness.managedChildren.count == 1)

		let reordered = FileTestFixtures.snapshot(files: [b, a])
		let secondID = try #require(
			(await harness.copySnapshot(
				reordered,
				at: CaptureTestSupport.baseTime.addingTimeInterval(20)
			))?.registerID
		)
		#expect(secondID != firstID)
		#expect(try harness.store.registers().count == 2)
		#expect(harness.managedChildren.count == 2)
	}
}
