import Foundation
import Testing

@testable import Put

extension FileRelinkStagingTests {
	@Test func overlayRelinkStaysMainActorAndReloadsPersistedMetadata()
		async throws
	{
		let root = try FileTestFixtures.makeTempDirectory()
		let originalFile = try FileTestFixtures.writeFile(
			"original.txt",
			in: root
		)
		let (harness, registerID, original) = try await captureRegister(
			storageMode: .reference,
			files: [originalFile]
		)
		try FileManager.default.removeItem(at: originalFile)
		let replacement = try FileTestFixtures.writeFile(
			"replacement.txt",
			in: root
		)
		let witness = RelinkPreparationWitness()
		let service = makeRelinkService(harness: harness, witness: witness)
		let spy = RelinkPutStoreSpy(base: harness.store as! SwiftDataPutStore)
		let overlay = OverlayStore(
			store: spy,
			fileReferences: service,
			loader: SwiftDataRegisterLoader(
				container: (harness.store as! SwiftDataPutStore).container,
				fileReferences: service
			)
		)
		await overlay.presentForTesting()
		#expect(overlay.missingReferences(for: registerID).map(\.index) == [0])

		try await overlay.relinkMissingReference(
			registerID: registerID,
			referenceIndex: 0,
			to: replacement
		)
		await overlay.loadVisibleRegistersForTesting()

		#expect(overlay.missingReferences(for: registerID).isEmpty)
		#expect(spy.savedRegisters.count == 1)
		#expect(spy.saveMainThreadFlags == [true])
		#expect(spy.registerReadMainThreadFlags.allSatisfy { $0 })
		#expect(witness.recorded.allSatisfy { !$0.isMainActor })
		let persisted = try #require(try harness.store.register(id: registerID))
		#expect(
			persisted.localMetadata?.files[0].displayName == "replacement.txt"
		)
		#expect(persisted.captureTime == original.captureTime)
	}
}
