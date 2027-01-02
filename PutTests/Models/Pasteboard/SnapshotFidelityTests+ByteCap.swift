import AppKit
import Foundation
import Testing

@testable import Put

extension SnapshotFidelityTests {
	@Test
	func capCountsOpaqueBytesFieldsManagedBytesAndRejectsWithoutPersisting()
		async throws
	{
		let snapshot = opaqueSnapshot(64)
		let payload = try JSONEncoder().encode(snapshot)
		#expect(payload.count > snapshot.representationByteCount)
		let register = RegisterSnapshot(
			id: UUID(),
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: .text,
			text: "kept",
			sourceAppBundleID: "com.apple.Safari",
			sourceAppName: "Safari",
			snapshotPayload: payload,
			localPayload: Data([1, 2, 3]),
			isSyncEligible: true
		)
		let searchText = "kept\nSafari\nsecond"
		let base =
			payload.count + 3 + 4 + searchText.utf8.count
			+ "text".utf8.count + "com.apple.Safari".utf8.count
			+ "Safari".utf8.count
		#expect(register.searchableText == searchText)
		#expect(RegisterByteAccounting.persistedBytes(for: register) == base)
		#expect(
			RegisterByteAccounting.persistedBytes(
				for: register,
				additionalManagedBytes: 10
			)
				== base + 10
		)

		let harness = try CaptureHarness(byteCap: 300)
		let big = opaqueSnapshot(300)
		harness.pasteboard.provide(big)
		#expect(await harness.monitor.pollOnce() == .skipped(.tooLarge))
		#expect(try harness.store.registers().isEmpty)
		#expect(
			harness.notices.specs.map(\.message) == [
				"Register is too large to save"
			]
		)
	}

	@Test
	func persistedBytesCountDerivedSearchUTF8OnceForMultibyteText() throws {
		let text = "Café 😀 第二行"
		let sourceName = "应用程式 👩‍💻"
		let bundleID = "com.example.Multibyte"
		let snapshot = PasteboardSnapshot.plainText(text)
		let snapshotPayload = try JSONEncoder().encode(snapshot)
		let localPayload = Data([1, 2, 3, 4])
		let register = RegisterSnapshot(
			id: UUID(),
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: .text,
			text: text,
			sourceAppBundleID: bundleID,
			sourceAppName: sourceName,
			snapshotPayload: snapshotPayload,
			localPayload: localPayload,
			isSyncEligible: true
		)
		let searchText = "\(text)\n\(sourceName)"
		let expected =
			snapshotPayload.count + localPayload.count + text.utf8.count
			+ "text".utf8.count + bundleID.utf8.count
			+ sourceName.utf8.count + searchText.utf8.count
		#expect(register.searchableText == searchText)
		#expect(
			RegisterByteAccounting.persistedBytes(for: register) == expected
		)
		#expect(
			RegisterByteAccounting.persistedBytes(
				for: register,
				searchableText: searchText
			) == expected
		)
		#expect(
			RegisterByteAccounting.persistedBytes(
				snapshotPayload: snapshotPayload,
				localPayload: localPayload,
				text: text,
				searchableText: searchText
			)
				== snapshotPayload.count + localPayload.count + text.utf8.count
				+ searchText.utf8.count
		)
		#expect(
			RegisterByteAccounting.persistedBytes(
				snapshotPayloadBytes: snapshotPayload.count,
				localPayloadBytes: localPayload.count,
				textBytes: text.utf8.count,
				searchableTextBytes: searchText.utf8.count
			) == snapshotPayload.count + localPayload.count + text.utf8.count
				+ searchText.utf8.count
		)
	}
}
