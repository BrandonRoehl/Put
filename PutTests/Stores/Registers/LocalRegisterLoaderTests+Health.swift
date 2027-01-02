import Foundation
import Testing

@testable import Put

extension LocalRegisterLoaderTests {
	@Test func localAdapterMatchesProductionMissingReferenceAndHealthBehavior()
		async throws
	{
		let store = try makeStore()
		let metadata = LocalRegisterMetadata(
			storageMode: .reference,
			files: [
				FileReferenceMetadata(
					itemIndex: 0,
					representationIndex: 0,
					elementIndex: 0,
					displayName: "gone.txt",
					originalPath: "/tmp/gone.txt",
					kind: .securityScopedBookmark(Data())
				)
			]
		)
		let fileRegister = try save(
			RegisterSnapshot(
				id: UUID(),
				registerBinID: historyID,
				kind: .files,
				localMetadataPayload: try JSONEncoder().encode(metadata),
				isSyncEligible: false,
				captureTime: base,
				entryTime: base,
				updatedAt: base
			),
			in: store
		)
		let missing = [MissingFileReference(index: 0, displayName: "gone.txt")]
		let production = SwiftDataRegisterLoader(
			container: store.container,
			fileReferences: LocalLoaderMissingReferenceStub([
				fileRegister.id: missing
			])
		)
		let local = LocalRegisterLoader(
			registers: [fileRegister],
			missingReferences: [fileRegister.id: missing],
			healthResults: [fileRegister.id: false]
		)

		let expected = try await production.loadRegisters(ids: [fileRegister.id]
		)
		let actual = try await local.loadRegisters(ids: [fileRegister.id])
		#expect(actual.map(\.presentation.missingReferences) == [missing])
		#expect(
			actual.map(\.presentation.missingReferences)
				== expected.map(\.presentation.missingReferences)
		)
		#expect(await production.canCommit(fileRegister) == false)
		#expect(await local.canCommit(fileRegister) == false)

		await local.setMissingReferences([], for: fileRegister.id)
		await local.setHealth(true, for: fileRegister.id)
		#expect(await local.canCommit(fileRegister))
	}

	@Test func localAdapterSupportsDeterministicCancellationAndGateHooks()
		async throws
	{
		let id = UUID()
		let snapshot = RegisterSnapshot(
			id: id,
			registerBinID: historyID,
			kind: .text,
			text: "Gated",
			isSyncEligible: true,
			captureTime: base,
			entryTime: base,
			updatedAt: base
		)
		let viewportGate = RegisterLoadGate()
		let healthGate = RegisterLoadGate()
		let loader = LocalRegisterLoader(
			registers: [snapshot],
			onRequest: { request in
				switch request {
				case .loadRegisters:
					await viewportGate.hold()
				case .canCommit:
					await healthGate.hold()
				case .summaries, .sourceApps, .loadSnapshot:
					break
				}
			}
		)

		let viewportTask = Task {
			try await loader.loadRegisters(ids: [id])
		}
		await viewportGate.waitUntilHeld()
		viewportTask.cancel()
		await viewportGate.release()
		await #expect(throws: CancellationError.self) {
			try await viewportTask.value
		}

		let healthTask = Task {
			await loader.canCommit(snapshot)
		}
		await healthGate.waitUntilHeld()
		healthTask.cancel()
		await healthGate.release()
		#expect(await healthTask.value == false)
	}
}
