import Foundation
import Testing

@testable import Put

struct FileRelinkStagingTests {
	let base = CaptureTestSupport.baseTime

	func captureRegister(
		storageMode: FileStorageMode,
		files: [URL]
	) async throws -> (
		harness: FileCaptureHarness, registerID: UUID,
		register: RegisterSnapshot
	) {
		let harness = try FileCaptureHarness(storageMode: storageMode)
		let registerID = try #require(
			(await harness.copySnapshot(FileTestFixtures.snapshot(files: files)))?
				.registerID
		)
		let register = try #require(try harness.store.register(id: registerID))
		return (harness, registerID, register)
	}

	func makeRelinkService(
		harness: FileCaptureHarness,
		managed: (any ManagedFileStoring)? = nil,
		witness: RelinkPreparationWitness? = nil,
		byteCap: Int = RegisterByteAccounting.maxPersistedBytes,
		persistencePreparation: (any RegisterPersistencePreparing)? = nil
	) -> LocalFileReferenceService {
		let service = LocalFileReferenceService(
			bookmarks: harness.bookmarks,
			managed: managed ?? harness.managedStore,
			byteCap: byteCap,
			fileRelinkPreparation: witness,
			persistencePreparation: persistencePreparation
				?? RegisterPersistencePreparer()
		)
		witness?.install(service)
		return service
	}

	func managedRelativePath(_ file: FileReferenceMetadata?) -> String? {
		guard case .managedCopy(let relativePath)? = file?.kind else {
			return nil
		}
		return relativePath
	}

	func managedGroupName(_ relativePath: String) -> String {
		String(relativePath.split(separator: "/").first ?? "")
	}

	func rootChildren(at root: URL) throws -> Set<String> {
		let fileManager = FileManager.default
		guard fileManager.fileExists(atPath: root.path) else { return [] }
		return Set(try fileManager.contentsOfDirectory(atPath: root.path))
	}
}
