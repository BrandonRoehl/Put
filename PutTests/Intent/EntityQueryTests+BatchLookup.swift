import Foundation
import Testing

@testable import Put

extension EntityQueryTests {
	@Test
	func savedShortcutBatchPreservesRequestedOrderDedupFallbackAndLockOmission()
		async throws
	{
		let store = try IntentFixtures.makeStore()
		let access = FakeRegisterBinAccess()
		let services = PutAppServices(store: store, access: access)
		let boardA = try store.createRegisterBin(
			name: "Board A",
			color: .blue,
			at: IntentFixtures.baseTime
		)
		let boardB = try store.createRegisterBin(
			name: "Board B",
			color: .green,
			at: IntentFixtures.baseTime
		)
		let locked = try store.createRegisterBin(
			name: "Locked",
			color: .red,
			at: IntentFixtures.baseTime
		)
		access.lockedBoardIDs.insert(locked.id)
		let idA = UUID()
		let idB = UUID()
		let idRich = UUID()
		let idFiles = UUID()
		let idImage = UUID()
		let idLocked = UUID()
		let capturedB = IntentFixtures.baseTime.addingTimeInterval(20)
		let enteredB = IntentFixtures.baseTime.addingTimeInterval(30)
		try IntentFixtures.saveRegister(
			in: store,
			id: idA,
			on: boardA.id,
			text: "Alpha",
			sourceAppName: "Notes",
			captureTime: IntentFixtures.baseTime,
			entryTime: IntentFixtures.baseTime
		)
		try IntentFixtures.saveRegister(
			in: store,
			id: idB,
			on: boardB.id,
			text: "Bravo",
			sourceAppName: "Mail",
			captureTime: capturedB,
			entryTime: enteredB
		)
		let richPayload = try JSONEncoder().encode(
			PasteboardSnapshot.plainText("Rich fallback")
		)
		try IntentFixtures.saveRegister(
			in: store,
			id: idRich,
			on: boardA.id,
			kind: .richText,
			text: nil,
			snapshotPayload: richPayload,
			entryTime: IntentFixtures.baseTime.addingTimeInterval(40)
		)
		let metadata = LocalRegisterMetadata(
			storageMode: .reference,
			files: [
				FileReferenceMetadata(
					itemIndex: 0,
					representationIndex: 0,
					elementIndex: 0,
					displayName: "Report.pdf",
					originalPath: "/tmp/Report.pdf",
					kind: .securityScopedBookmark(Data("bookmark".utf8))
				)
			]
		)
		try IntentFixtures.saveRegister(
			in: store,
			id: idFiles,
			on: boardB.id,
			kind: .files,
			text: nil,
			localMetadataPayload: try JSONEncoder().encode(metadata),
			isSyncEligible: false,
			entryTime: IntentFixtures.baseTime.addingTimeInterval(50)
		)
		try IntentFixtures.saveRegister(
			in: store,
			id: idImage,
			on: boardA.id,
			kind: .image,
			text: nil,
			snapshotPayload: Data([0x89, 0x50, 0x4E, 0x47]),
			localPayload: Data(repeating: 0x89, count: 64),
			isSyncEligible: false,
			entryTime: IntentFixtures.baseTime.addingTimeInterval(60)
		)
		try IntentFixtures.saveRegister(
			in: store,
			id: idLocked,
			on: locked.id,
			text: "Secret",
			entryTime: IntentFixtures.baseTime.addingTimeInterval(70)
		)
		let query = RegisterEntityQuery(services: services)

		let entities = try await query.entities(
			for: [
				idB, UUID(), idA, idB, idLocked, idRich, idFiles, idImage,
			]
		)
		try #require(
			entities.count == 5,
			"got \(entities.map(\.id)) expected \([idB, idA, idRich, idFiles, idImage])"
		)
		#expect(
			entities.map(\.id) == [idB, idA, idRich, idFiles, idImage]
		)
		let entityA = entities[1]
		#expect(entityA.summary == "Alpha")
		#expect(entityA.kind == .text)
		#expect(entityA.sourceAppName == "Notes")
		#expect(entityA.registerBinName == "Board A")
		let entityB = entities[0]
		#expect(entityB.summary == "Bravo")
		#expect(entityB.kind == .text)
		#expect(entityB.sourceAppName == "Mail")
		#expect(entityB.registerBinName == "Board B")
		#expect(entityB.captureTime == capturedB)
		#expect(entityB.entryTime == enteredB)
		#expect(entities[2].summary == "Rich fallback")
		#expect(entities[2].kind == .richText)
		#expect(entities[3].summary == "Report.pdf")
		#expect(entities[3].kind == .files)
		#expect(entities[4].summary == "Image")
		#expect(entities[4].kind == .image)
		#expect(entities.allSatisfy { $0.id != idLocked })

		let repeated = try await query.entities(for: [idRich, idA])
		#expect(repeated.map(\.id) == [idRich, idA])
		#expect(repeated.first?.summary == "Rich fallback")
	}
}
