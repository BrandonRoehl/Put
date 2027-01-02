import Foundation
import SwiftData
import Testing

@testable import Put

struct SyncProjectionSourceTests {
	@Test func canonicalSourceFetchesOnlyProjectionEligibleRowsWithoutSorting()
		throws
	{
		let store = try StorageFixtures.makeStore()
		let base = StorageFixtures.timestamp
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		let text = SyncTestFixtures.textRegister(text: "text", at: base)
		let rich = RegisterSnapshot(
			id: UUID(),
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: .richText,
			text: "rich",
			isSyncEligible: true,
			captureTime: base,
			entryTime: base.addingTimeInterval(3),
			updatedAt: base
		)
		let link = RegisterSnapshot(
			id: UUID(),
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: .link,
			text: "https://example.com",
			isSyncEligible: true,
			captureTime: base,
			entryTime: base.addingTimeInterval(1),
			updatedAt: base
		)
		let localOnly: [RegisterSnapshot] = [
			RegisterSnapshot(
				id: UUID(),
				registerBinID: RegisterBinIdentifiers.clipboardHistory,
				kind: .image,
				localPayload: Data([1]),
				isSyncEligible: true,
				captureTime: base,
				entryTime: base
			),
			RegisterSnapshot(
				id: UUID(),
				registerBinID: RegisterBinIdentifiers.clipboardHistory,
				kind: .files,
				localMetadataPayload: Data([2]),
				isSyncEligible: true,
				captureTime: base,
				entryTime: base
			),
			RegisterSnapshot(
				id: UUID(),
				registerBinID: RegisterBinIdentifiers.clipboardHistory,
				kind: .richText,
				text: "embedded attachment",
				localPayload: Data([3]),
				isSyncEligible: true,
				captureTime: base,
				entryTime: base
			),
			RegisterSnapshot(
				id: UUID(),
				registerBinID: RegisterBinIdentifiers.clipboardHistory,
				kind: .link,
				text: "https://local.example",
				isSyncEligible: false,
				captureTime: base,
				entryTime: base
			),
		]
		for register in [text, rich, link] + localOnly {
			try store.saveRegister(register)
		}

		var observations:
			[(descriptor: FetchDescriptor<Register>, count: Int)] =
				[]
		store.registerFetchObserver = { descriptor, count in
			observations.append((descriptor, count))
		}
		let source = try store.canonicalProjectionSource()
		store.registerFetchObserver = nil
		let projected = try store.projectionSnapshot()

		#expect(observations.count == 1)
		#expect(observations.first?.count == 3)
		#expect(observations.first?.descriptor.sortBy.isEmpty == true)
		#expect(Set(source.registers.map(\.id)) == [text.id, rich.id, link.id])
		#expect(projected.registers.map(\.id) == [rich.id, link.id, text.id])
	}

	@Test func thousandMixedRegistersFetchOnlyEligibleRows() throws {
		let store = try StorageFixtures.makeStore()
		let base = StorageFixtures.timestamp
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		var eligibleIDs = Set<UUID>()
		for index in 0..<1_000 {
			let id = UUID()
			let kind: RegisterKind
			switch index % 10 {
			case 0..<4:
				kind = .text
			case 4..<6:
				kind = .richText
			case 6..<7:
				kind = .link
			case 7..<9:
				kind = .image
			default:
				kind = .files
			}
			let eligible = kind.supportsSync
			if eligible { eligibleIDs.insert(id) }
			try store.saveRegister(
				RegisterSnapshot(
					id: id,
					registerBinID: RegisterBinIdentifiers.clipboardHistory,
					kind: kind,
					text: eligible ? "register \(index)" : nil,
					snapshotPayload: eligible
						? Data("payload \(index)".utf8) : nil,
					localPayload: kind == .image ? Data([1]) : nil,
					localMetadataPayload: kind == .files ? Data([2]) : nil,
					isSyncEligible: eligible,
					captureTime: base.addingTimeInterval(Double(index)),
					entryTime: base.addingTimeInterval(Double(index)),
					updatedAt: base
				)
			)
		}
		var observedCounts: [Int] = []
		store.registerFetchObserver = { _, count in
			observedCounts.append(count)
		}

		let source = try store.canonicalProjectionSource()
		store.registerFetchObserver = nil

		#expect(observedCounts == [700])
		#expect(Set(source.registers.map(\.id)) == eligibleIDs)
	}
}
