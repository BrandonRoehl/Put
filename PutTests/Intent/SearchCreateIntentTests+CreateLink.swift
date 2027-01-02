import Foundation
import Testing

@testable import Put

extension SearchCreateIntentTests {
	@Test func createLinkRegisterEncodesURLSnapshotAndRefreshes() throws {
		let store = try IntentFixtures.makeStore()
		let custom = try store.createRegisterBin(
			name: "Links",
			color: .orange,
			at: base
		)
		let timestamp = base.addingTimeInterval(100)
		let service = PutIntentService(store: store, now: { timestamp })
		var refreshCount = 0
		service.onStoreMutated = { refreshCount += 1 }
		let url = try #require(URL(string: "https://example.com/Path?x=1#frag"))

		let register = try service.createLinkRegister(url: url)
		#expect(register.kind == .link)
		#expect(register.text == url.absoluteString)
		#expect(register.registerBinID == historyID)
		#expect(register.captureTime == timestamp)
		#expect(register.entryTime == timestamp)
		#expect(register.updatedAt == timestamp)
		#expect(register.isSyncEligible)
		#expect(register.isProjectionEligible)
		#expect(register.localPayload == nil)
		#expect(register.localMetadataPayload == nil)

		let snapshot = try #require(register.capturedSnapshot)
		#expect(snapshot.registerKind == .link)
		#expect(snapshot.plainTextProjection == url.absoluteString)
		#expect(snapshot.items.count == 1)
		#expect(
			snapshot.items[0].representations == [
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.url,
					data: Data(url.absoluteString.utf8)
				)
			]
		)
		#expect(try store.register(id: register.id) == register)
		let projection = try store.projectionSnapshot()
		#expect(projection.registers.map(\.id) == [register.id])
		#expect(projection.registers.first?.kind == .link)
		#expect(
			projection.registers.first?.payloadData
				== register.syncSafeSnapshotPayload
		)
		#expect(refreshCount == 1)

		let customRegister = try service.createLinkRegister(
			url: url,
			registerBinID: custom.id
		)
		#expect(customRegister.registerBinID == custom.id)
		#expect(
			try store.fetchRegister(id: customRegister.id)?.searchableText?
				.contains("example.com") == true
		)
		#expect(refreshCount == 2)
	}

	@Test func createLinkRegisterRejectsBlankRelativeFileAndMalformedURLs()
		throws
	{
		let store = try IntentFixtures.makeStore()
		let service = PutIntentService(store: store, now: { self.base })
		var refreshCount = 0
		service.onStoreMutated = { refreshCount += 1 }

		let invalidStrings: [(String, PutIntentError)] = [
			("", .blankURL),
			("   \n", .blankURL),
			("relative/path", .relativeURL),
			("example.com", .relativeURL),
			("file:///tmp/note.txt", .fileURLNotAllowed),
			("https://", .invalidURL),
			("custom:", .invalidURL),
		]
		for (raw, expected) in invalidStrings {
			#expect(throws: expected) {
				try service.createLinkRegister(urlString: raw)
			}
		}
		let relative = try #require(URL(string: "relative/path"))
		#expect(throws: PutIntentError.relativeURL) {
			try service.createLinkRegister(url: relative)
		}
		let whitespace = try #require(URL(string: "   "))
		#expect(throws: PutIntentError.blankURL) {
			try service.createLinkRegister(url: whitespace)
		}
		let fileURL = URL(fileURLWithPath: "/tmp/note.txt")
		#expect(throws: PutIntentError.fileURLNotAllowed) {
			try service.createLinkRegister(url: fileURL)
		}
		for error in [
			PutIntentError.blankURL, .relativeURL, .fileURLNotAllowed,
			.invalidURL,
		] {
			#expect(error.errorDescription?.isEmpty == false)
		}
		#expect(try store.registers().isEmpty)
		#expect(refreshCount == 0)
	}
}
