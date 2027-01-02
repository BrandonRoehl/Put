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
		let base =
			payload.count + 3 + 4
			+ RegisterByteAccounting.persistedFieldBytes(for: register)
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
}
