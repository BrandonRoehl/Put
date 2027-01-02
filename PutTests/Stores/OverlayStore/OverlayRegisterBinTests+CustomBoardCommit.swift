import Foundation
import Testing

@testable import Put

extension OverlayRegisterBinTests {
	@Test func customBoardCommitAndRelinkWorkForActiveRegisterBin() async throws
	{
		let root = try FileTestFixtures.makeTempDirectory()
		let file = try FileTestFixtures.writeFile("doc.txt", in: root)
		let harness = try FileCaptureHarness(storageMode: .reference)
		let registerID = try #require(
			(await harness.copySnapshot(
				FileTestFixtures.snapshot(files: [file])
			))?.registerID
		)
		let custom = try harness.store.createRegisterBin(
			name: "Files",
			color: .green,
			at: base
		)
		_ = try harness.store.moveRegister(
			id: registerID,
			toRegisterBin: custom.id,
			at: base.addingTimeInterval(10)
		)
		try FileManager.default.removeItem(at: file)

		var committed: [UUID] = []
		let overlay = OverlayStore(
			store: harness.store,
			fileReferences: harness.fileReferences,
			loader: SwiftDataRegisterLoader(
				container: (harness.store as! SwiftDataPutStore).container,
				fileReferences: harness.fileReferences
			)
		)
		overlay.onCommit = { committed.append($0.id) }
		await overlay.presentForTesting()
		#expect(overlay.activeRegisterBinID == historyID)
		overlay.selectRegisterBin(id: custom.id)
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.registers.map(\.id) == [registerID])
		#expect(overlay.selectedRegisterID == registerID)
		#expect(overlay.missingReferences(for: registerID).count == 1)
		overlay.commitSelected()
		await overlay.waitForPendingRegisterAction()
		#expect(committed.isEmpty)

		let replacement = try FileTestFixtures.writeFile(
			"relinked.txt",
			in: root
		)
		try await overlay.relinkMissingReference(
			registerID: registerID,
			referenceIndex: 0,
			to: replacement
		)
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.missingReferences(for: registerID).isEmpty)
		overlay.commitSelected()
		await overlay.waitForPendingRegisterAction()
		#expect(committed == [registerID])
	}
}
