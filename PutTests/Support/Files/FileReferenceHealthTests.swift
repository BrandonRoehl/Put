import Foundation
import Testing

@testable import Put

struct FileReferenceHealthTests {
	@Test func bookmarkResolutionFailureIsReportedAsMissing() async throws {
		let root = try FileTestFixtures.makeTempDirectory()
		let file = try FileTestFixtures.writeFile("doc.txt", in: root)
		let harness = try FileCaptureHarness(storageMode: .reference)
		let registerID = try #require(
			(await harness.copySnapshot(
				FileTestFixtures.snapshot(files: [file])
			))?.registerID
		)
		let register = try #require(try harness.store.register(id: registerID))
		let bookmark = try #require(firstBookmark(in: register))
		harness.bookmarks.failResolutionTokens.insert(bookmark)
		#expect(
			harness.fileReferences.missingReferences(for: register).count == 1
		)
		#expect(
			await CommitPlanner.plan(
				for: register,
				fileReferences: harness.fileReferences
			) == nil
		)
	}

	private func firstBookmark(in register: RegisterSnapshot) -> Data? {
		guard
			case .securityScopedBookmark(let data)? = register.localMetadata?
				.files.first?.kind
		else {
			return nil
		}
		return data
	}
}
