import Foundation
import Testing

@testable import Put

extension CaptureAdmissionIntegrationTests {
	@Test
	func duplicateCoalescingRecountsReplacedSourceAppSearchAndPreservesOld()
		async throws
	{
		let text = "Duplicate 😀 café"
		let initial = SourceApp(
			bundleID: "com.example.Initial",
			name: "Safari"
		)
		let refreshed = SourceApp(
			bundleID: "com.example.Refreshed",
			name: "应用程式 👩‍💻"
		)
		let initialExpected = try ByteCapTestSupport.plainTextExpected(
			text: text,
			bundleID: initial.bundleID ?? "",
			sourceName: initial.name ?? ""
		)
		let refreshedExpected = try ByteCapTestSupport.plainTextExpected(
			text: text,
			bundleID: refreshed.bundleID ?? "",
			sourceName: refreshed.name ?? ""
		)
		#expect(initialExpected.bytes < refreshedExpected.bytes - 1)

		let over = try CaptureHarness(byteCap: refreshedExpected.bytes - 1)
		let olderID = try #require(
			(await over.copy(
				"older",
				at: base.addingTimeInterval(-1),
				app: initial
			))?.registerID
		)
		let duplicateID = try #require(
			(await over.copy(text, at: base, app: initial))?.registerID
		)
		let original = try #require(
			try over.store.register(id: duplicateID)
		)
		try over.store.setSetting("1", forKey: HistoryCapacity.settingKey)
		let rejected = await over.copy(
			text,
			at: base.addingTimeInterval(30),
			app: refreshed
		)
		#expect(rejected == .skipped(.tooLarge))
		#expect(try over.store.register(id: duplicateID) == original)
		#expect(try over.store.register(id: olderID) != nil)
		#expect(try over.store.registers().count == 2)
		#expect(
			try over.store.fetchRegister(id: duplicateID)?.searchableText
				== initialExpected.search
		)

		let exact = try CaptureHarness(byteCap: refreshedExpected.bytes)
		let firstID = try #require(
			(await exact.copy(text, at: base, app: initial))?.registerID
		)
		let coalesced = await exact.copy(
			text,
			at: base.addingTimeInterval(30),
			app: refreshed
		)
		#expect(coalesced == .coalesced(firstID))
		let updated = try #require(try exact.store.register(id: firstID))
		#expect(updated.sourceAppBundleID == refreshed.bundleID)
		#expect(updated.sourceAppName == refreshed.name)
		#expect(updated.searchableText == refreshedExpected.search)
		#expect(
			try #require(try exact.store.fetchRegister(id: firstID))?
				.searchableText == refreshedExpected.search
		)
		#expect(
			ByteCapTestSupport.totalBytes(
				for: updated,
				searchableText: refreshedExpected.search
			) == refreshedExpected.bytes
		)
		#expect(
			RegisterByteAccounting.persistedBytes(for: updated)
				== refreshedExpected.bytes
		)
	}
}
