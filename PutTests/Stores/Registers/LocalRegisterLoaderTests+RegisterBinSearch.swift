import Foundation
import Testing

@testable import Put

extension LocalRegisterLoaderTests {
	@Test func localAdapterMatchesProductionMultiRegisterBinSearchOrder()
		async throws
	{
		let store = try makeStore()
		let boardA = try store.createRegisterBin(
			name: "A",
			color: .red,
			at: base
		)
		let boardB = try store.createRegisterBin(
			name: "B",
			color: .blue,
			at: base
		)
		let entries: [(String, UUID, TimeInterval)] = [
			("Feedback", historyID, 10),
			("Feedback A tie", boardA.id, 20),
			("Feedback B tie", boardB.id, 20),
			("Feedback B newest", boardB.id, 30),
			("Unrelated", boardA.id, 40),
		]
		for (text, boardID, time) in entries {
			let date = base.addingTimeInterval(time)
			_ = try save(
				RegisterSnapshot(
					id: UUID(),
					registerBinID: boardID,
					kind: .text,
					text: text,
					sourceAppName: "Notes",
					isSyncEligible: true,
					captureTime: date,
					entryTime: date,
					updatedAt: date
				),
				in: store
			)
		}
		let snapshots = try store.registers()
		let production = SwiftDataRegisterLoader(container: store.container)
		let local = LocalRegisterLoader(registers: snapshots)
		let scope = [historyID, boardA.id, boardB.id]

		for query in ["", "feedback", "FEEDBACK", "missing"] {
			let expected = try await production.summaries(
				onRegisterBins: scope,
				matching: query
			)
			let actual = try await local.summaries(
				onRegisterBins: scope,
				matching: query
			)
			#expect(actual == expected)
		}
		let subset = [boardA.id, boardB.id]
		#expect(
			try await local.summaries(
				onRegisterBins: subset,
				matching: "feedback"
			)
				== (try await production.summaries(
					onRegisterBins: subset,
					matching: "feedback"
				))
		)
	}
}
