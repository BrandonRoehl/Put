import Foundation
import SwiftData

/// Canonical local SwiftData store. Never configured with CloudKit.
final class SwiftDataPutStore: PutStore {
	let container: ModelContainer
	lazy var search = SwiftDataRegisterSearch(container: container)
	let context: ModelContext
	let imageExportMaintenance: (any ImageExportMaintaining)?
	/// Deterministic test seam: the next saveOrRollback fails and rolls back.
	var injectedSaveFailure: Error?
	/// Deterministic test seam for counting saves through public operations.
	var saveObserver: (() -> Void)?
	/// Deterministic test seam for observing Register fetch breadth through public operations.
	var registerFetchObserver: ((FetchDescriptor<Register>, Int) -> Void)?
	/// Monotonic revision advanced after each committed projection-affecting save.
	private(set) var projectionRevision: UInt64 = 0

	func recordProjectionCommit() {
		projectionRevision &+= 1
	}

	init(
		container: ModelContainer,
		imageExportMaintenance: (any ImageExportMaintaining)? = nil
	) {
		self.container = container
		self.context = ModelContext(container)
		self.imageExportMaintenance = imageExportMaintenance
	}

	convenience init(
		configuration: ModelConfiguration,
		imageExportMaintenance: (any ImageExportMaintaining)? = nil
	) throws {
		let container = try ModelContainer(
			for: CanonicalSchema.schema,
			configurations: [configuration]
		)
		self.init(
			container: container,
			imageExportMaintenance: imageExportMaintenance
		)
	}

	/// Best-effort cleanup for derived image exports after canonical deletion succeeds.
	func cleanupImageExports(for registerIDs: [UUID]) {
		guard let imageExportMaintenance, !registerIDs.isEmpty else { return }
		imageExportMaintenance.removeExports(for: registerIDs)
	}

	/// Register identities used by the launch sweep for orphaned image exports.
	func registerIDs() throws -> Set<UUID> {
		Set(try context.fetch(FetchDescriptor<Register>()).map(\.id))
	}

	func fetchRegisters(_ descriptor: FetchDescriptor<Register>) throws
		-> [Register]
	{
		let models = try context.fetch(descriptor)
		registerFetchObserver?(descriptor, models.count)
		return models
	}
}
