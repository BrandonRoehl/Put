import Foundation

extension LocalFileReferenceService {
	/// Relinks one missing reference and persists the updated Register.
	///
	/// MainActor owns the canonical Register read, validation, byte-cap decision, and save.
	/// Bookmark creation, managed staging/copying/byte counting, finalization, and cleanup
	/// execute through the nonisolated preparation seam. The persisted Register identity is
	/// revalidated before saving so an overlapping relink cannot write stale metadata.
	@MainActor
	@discardableResult
	func relink(
		registerID: UUID,
		referenceIndex: Int,
		to url: URL,
		in store: any PutStore
	) async throws -> RegisterSnapshot {
		try Task.checkCancellation()
		guard let base = try store.register(id: registerID) else {
			throw FileReferenceError.registerNotFound
		}
		guard let metadata = base.localMetadata,
			metadata.files.indices.contains(referenceIndex)
		else {
			throw FileReferenceError.missingReference
		}
		guard let baseSnapshot = base.capturedSnapshot else {
			throw FileReferenceError.missingSnapshot
		}
		let preparation = relinkPreparation
		let staged: StagedFileCapture
		do {
			staged = try await preparation.prepareRelink(
				FileRelinkPreparationInput(
					register: base,
					referenceIndex: referenceIndex,
					replacementURL: url,
					groupID: UUID()
				)
			)
		} catch let error as CancellationError {
			throw error
		} catch let error as FileReferenceError {
			throw error
		} catch {
			throw FileReferenceError.storageFailed
		}
		if Task.isCancelled {
			await preparation.discardStaged(staged)
			throw CancellationError()
		}
		let updated: RegisterSnapshot
		let updatedSnapshot: PasteboardSnapshot
		do {
			let update = try makeUpdatedRegister(
				from: base,
				snapshot: baseSnapshot,
				metadata: staged.metadata,
				referenceIndex: referenceIndex,
				replacementURL: url
			)
			updated = update.register
			updatedSnapshot = update.snapshot
		} catch {
			await preparation.discardStaged(staged)
			throw error
		}
		let persistencePreparation = persistencePreparation
		let prepared: PreparedRegisterWrite
		do {
			prepared = try await persistencePreparation.prepare(
				RegisterPersistencePreparationInput(
					register: updated,
					capturedSnapshot: updatedSnapshot,
					localMetadata: staged.metadata
				)
			)
		} catch is CancellationError {
			await preparation.discardStaged(staged)
			throw CancellationError()
		} catch {
			await preparation.discardStaged(staged)
			throw FileReferenceError.storageFailed
		}
		guard !Task.isCancelled else {
			await preparation.discardStaged(staged)
			throw CancellationError()
		}
		let currentBeforeFinalize: RegisterSnapshot?
		do {
			currentBeforeFinalize = try store.register(id: registerID)
		} catch {
			await preparation.discardStaged(staged)
			throw error
		}
		guard let currentBeforeFinalize, currentBeforeFinalize == base else {
			await preparation.discardStaged(staged)
			throw CancellationError()
		}
		guard
			RegisterByteAccounting.persistedBytes(for: prepared) <= byteCap
		else {
			await preparation.discardStaged(staged)
			throw FileReferenceError.tooLarge
		}
		let finalized: FinalizedFileCapture
		do {
			finalized = try await preparation.finalize(staged)
		} catch {
			await preparation.discardStaged(staged)
			if Task.isCancelled || error is CancellationError {
				throw CancellationError()
			}
			if let fileError = error as? FileReferenceError {
				throw fileError
			}
			throw FileReferenceError.storageFailed
		}
		if Task.isCancelled {
			await preparation.discardFinalized(finalized)
			throw CancellationError()
		}
		let current: RegisterSnapshot?
		do {
			current = try store.register(id: registerID)
		} catch {
			await preparation.discardFinalized(finalized)
			throw error
		}
		guard let current else {
			await preparation.discardFinalized(finalized)
			throw FileReferenceError.registerNotFound
		}
		guard current == base else {
			await preparation.discardFinalized(finalized)
			throw CancellationError()
		}
		do {
			try store.saveRegister(prepared)
		} catch {
			await preparation.discardFinalized(finalized)
			throw error
		}
		return updated
	}

	/// Builds the updated Register value on MainActor from immutable staged metadata.
	func makeUpdatedRegister(
		from register: RegisterSnapshot,
		snapshot: PasteboardSnapshot,
		metadata: LocalRegisterMetadata?,
		referenceIndex: Int,
		replacementURL url: URL
	) throws -> (register: RegisterSnapshot, snapshot: PasteboardSnapshot) {
		guard let metadata, metadata.files.indices.contains(referenceIndex)
		else {
			throw FileReferenceError.storageFailed
		}
		let file = metadata.files[referenceIndex]
		let occurrence = PasteboardFileOccurrence(
			itemIndex: file.itemIndex,
			representationIndex: file.representationIndex,
			elementIndex: file.elementIndex,
			url: url
		)
		let updatedSnapshot = snapshot.replacingFileURL(
			occurrence: occurrence,
			with: url
		)
		guard let metadataPayload = try? JSONEncoder().encode(metadata),
			let snapshotPayload = try? JSONEncoder().encode(updatedSnapshot)
		else {
			throw FileReferenceError.storageFailed
		}
		var updated = register
		updated.localMetadataPayload = metadataPayload
		updated.snapshotPayload = snapshotPayload
		updated.text = updatedSnapshot.plainTextProjection ?? register.text
		updated.updatedAt = Date()
		return (updated, updatedSnapshot)
	}
}
