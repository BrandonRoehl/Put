import Foundation
import SwiftData
import Testing

@testable import Put

extension PutStoreTests {
	@Test func linkPayloadProjectsAndSurvivesRemoteUpsert() async throws {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory())
		let id = UUID()
		let localSnapshot = PasteboardSnapshot(
			items: [
				PasteboardItemSnapshot(
					representations: [
						PasteboardRepresentationSnapshot(
							type: PasteboardTypeName.url,
							data: Data("https://example.com/one".utf8)
						),
						PasteboardRepresentationSnapshot(
							type: PasteboardTypeName.utf8PlainText,
							data: Data("https://example.com/one".utf8)
						),
					]
				)
			]
		)
		try store.saveRegister(
			RegisterSnapshot(
				id: id,
				registerBinID: RegisterBinIdentifiers.clipboardHistory,
				kind: .link,
				text: "https://example.com/one",
				sourceAppBundleID: "com.example.Browser",
				sourceAppName: "Browser",
				snapshotPayload: try JSONEncoder().encode(localSnapshot),
				isSyncEligible: true,
				captureTime: StorageFixtures.timestamp,
				entryTime: StorageFixtures.timestamp,
				updatedAt: StorageFixtures.timestamp
			)
		)

		let projected = try #require(store.projectionSnapshot().registers.first)
		#expect(projected.payloadData != nil)
		#expect(
			projected.payloadData.flatMap {
				try? JSONDecoder().decode(PasteboardSnapshot.self, from: $0)
			} == localSnapshot
		)

		let remoteSnapshot = PasteboardSnapshot(
			items: [
				PasteboardItemSnapshot(
					representations: [
						PasteboardRepresentationSnapshot(
							type: PasteboardTypeName.url,
							data: Data("https://example.com/two".utf8)
						),
						PasteboardRepresentationSnapshot(
							type: PasteboardTypeName.utf8PlainText,
							data: Data("https://example.com/two".utf8)
						),
					]
				)
			]
		)
		let remote = ProjectedRegisterSnapshot(
			id: id,
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: .link,
			text: "https://example.com/two",
			payloadData: try JSONEncoder().encode(remoteSnapshot),
			captureTime: StorageFixtures.timestamp,
			entryTime: StorageFixtures.timestamp,
			updatedAt: StorageFixtures.timestamp.addingTimeInterval(60)
		)
		try store.applyRemoteRegister(remote)

		let fetched = try store.register(id: id)
		let stored = try #require(fetched)
		#expect(stored.kind == .link)
		#expect(stored.sourceAppBundleID == "com.example.Browser")
		#expect(stored.capturedSnapshot == remoteSnapshot)
		let plan = try #require(await CommitPlanner.plan(for: stored))
		#expect(plan.pasteboardSnapshot == remoteSnapshot)
	}

	@Test func richTextPayloadProjectsAndSurvivesRemoteUpsert() async throws {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory())
		let id = UUID()
		let localSnapshot = PasteboardSnapshot(
			items: [
				PasteboardItemSnapshot(representations: [
					PasteboardRepresentationSnapshot(
						type: PasteboardTypeName.rtf,
						data: Data("{\\rtf1\\ansi Local}".utf8)
					),
					PasteboardRepresentationSnapshot(
						type: PasteboardTypeName.html,
						data: Data("<b>Local</b>".utf8)
					),
					PasteboardRepresentationSnapshot(
						type: PasteboardTypeName.utf8PlainText,
						data: Data("Local".utf8)
					),
				])
			]
		)
		try store.saveRegister(
			RegisterSnapshot(
				id: id,
				registerBinID: RegisterBinIdentifiers.clipboardHistory,
				kind: .richText,
				text: "Local",
				snapshotPayload: try JSONEncoder().encode(localSnapshot),
				isSyncEligible: true,
				captureTime: StorageFixtures.timestamp,
				entryTime: StorageFixtures.timestamp,
				updatedAt: StorageFixtures.timestamp
			)
		)

		let projected = try #require(store.projectionSnapshot().registers.first)
		let projectedPayload = try #require(projected.payloadData)
		#expect(
			try JSONDecoder().decode(
				PasteboardSnapshot.self,
				from: projectedPayload
			)
				== localSnapshot
		)

		let remoteSnapshot = PasteboardSnapshot(
			items: [
				PasteboardItemSnapshot(representations: [
					PasteboardRepresentationSnapshot(
						type: PasteboardTypeName.rtf,
						data: Data("{\\rtf1\\ansi Remote}".utf8)
					),
					PasteboardRepresentationSnapshot(
						type: PasteboardTypeName.html,
						data: Data("<b>Remote</b>".utf8)
					),
					PasteboardRepresentationSnapshot(
						type: PasteboardTypeName.utf8PlainText,
						data: Data("Remote".utf8)
					),
				])
			]
		)
		let remote = ProjectedRegisterSnapshot(
			id: id,
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: .richText,
			text: "Remote",
			payloadData: try JSONEncoder().encode(remoteSnapshot),
			captureTime: StorageFixtures.timestamp,
			entryTime: StorageFixtures.timestamp,
			updatedAt: StorageFixtures.timestamp.addingTimeInterval(60)
		)
		try store.applyRemoteRegister(remote)

		let stored = try #require(try store.register(id: id))
		#expect(stored.capturedSnapshot == remoteSnapshot)
		let plan = try #require(await CommitPlanner.plan(for: stored))
		#expect(plan.pasteboardSnapshot == remoteSnapshot)
	}
}
