import Foundation

extension RegisterCaptureProcessor {
	func coalesceDuplicate(
		newest: RegisterSnapshot,
		snapshot: PasteboardSnapshot,
		sourceApp: SourceApp?,
		now: Date
	) async throws -> CaptureOutcome {
		var refreshed = newest
		refreshed.captureTime = now
		refreshed.entryTime = now
		refreshed.updatedAt = now
		refreshed.sourceAppBundleID = sourceApp?.bundleID
		refreshed.sourceAppName = sourceApp?.name
		let prepared: PreparedRegisterWrite
		do {
			prepared = try await persistencePreparation.prepare(
				RegisterPersistencePreparationInput(
					register: refreshed,
					capturedSnapshot: snapshot
				)
			)
		} catch is CancellationError {
			// Capture reports cancelled preparation as a failed capture.
			return .skipped(.storageFailed)
		} catch {
			return .skipped(.storageFailed)
		}
		guard !Task.isCancelled else { return .skipped(.storageFailed) }
		let latest = try store.newestClipboardHistoryRegister()
		guard let latest, latest.id == newest.id, latest == newest else {
			return .skipped(.storageFailed)
		}
		guard RegisterByteAccounting.persistedBytes(for: prepared) <= byteCap
		else {
			return .skipped(.tooLarge)
		}
		try store.saveRegister(prepared)
		return .coalesced(newest.id)
	}

	func admitNewCapture(
		preparedCapture: PreparedRegisterCapture,
		sourceApp: SourceApp?,
		now: Date
	) async throws -> CaptureOutcome {
		let snapshot = preparedCapture.snapshot
		let kind = preparedCapture.kind
		let plainText = preparedCapture.plainText
		let snapshotPayload = preparedCapture.snapshotPayload

		let registerID = UUID()
		var stagedFiles: StagedFileCapture?
		if snapshot.containsFileReferences {
			guard let filePreparation else { return .skipped(.storageFailed) }
			do {
				stagedFiles = try await filePreparation.prepare(
					FileCapturePreparationInput(
						snapshot: snapshot,
						mode: storageModeProvider(),
						groupID: registerID
					)
				)
			} catch is CancellationError {
				return .skipped(.storageFailed)
			} catch {
				return .skipped(.storageFailed)
			}
			if Task.isCancelled {
				await discardStaged(stagedFiles)
				return .skipped(.storageFailed)
			}
		}

		var localMetadataPayload: Data?
		if let metadata = stagedFiles?.metadata {
			guard let encoded = try? JSONEncoder().encode(metadata) else {
				await discardStaged(stagedFiles)
				return .skipped(.storageFailed)
			}
			localMetadataPayload = encoded
		}

		let isLocalOnly =
			snapshot.containsLocalOnlyContent || stagedFiles?.metadata != nil
		let register = RegisterSnapshot(
			id: registerID,
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: kind,
			text: plainText,
			sourceAppBundleID: sourceApp?.bundleID,
			sourceAppName: sourceApp?.name,
			snapshotPayload: snapshotPayload,
			localPayload: nil,
			localMetadataPayload: localMetadataPayload,
			isSyncEligible: kind.supportsSync && !isLocalOnly,
			captureTime: now,
			entryTime: now,
			updatedAt: now
		)
		let prepared: PreparedRegisterWrite
		do {
			prepared = try await persistencePreparation.prepare(
				RegisterPersistencePreparationInput(
					register: register,
					capturedSnapshot: snapshot,
					localMetadata: stagedFiles?.metadata
				)
			)
		} catch is CancellationError {
			await discardStaged(stagedFiles)
			return .skipped(.storageFailed)
		} catch {
			await discardStaged(stagedFiles)
			return .skipped(.storageFailed)
		}
		guard !Task.isCancelled else {
			await discardStaged(stagedFiles)
			return .skipped(.storageFailed)
		}
		guard RegisterByteAccounting.persistedBytes(for: prepared) <= byteCap
		else {
			await discardStaged(stagedFiles)
			return .skipped(.tooLarge)
		}

		var finalizedFiles: FinalizedFileCapture?
		if let stagedFiles {
			guard let filePreparation else {
				await discardStaged(stagedFiles)
				return .skipped(.storageFailed)
			}
			do {
				finalizedFiles = try await filePreparation.finalize(stagedFiles)
			} catch is CancellationError {
				await discardStaged(stagedFiles)
				return .skipped(.storageFailed)
			} catch {
				await discardStaged(stagedFiles)
				return .skipped(.storageFailed)
			}
			if Task.isCancelled {
				if let finalizedFiles {
					await filePreparation.discardFinalized(finalizedFiles)
				}
				return .skipped(.storageFailed)
			}
		}
		guard !Task.isCancelled else {
			if let finalizedFiles {
				await filePreparation?.discardFinalized(finalizedFiles)
			}
			return .skipped(.storageFailed)
		}
		do {
			try store.saveRegister(prepared)
		} catch {
			if let finalizedFiles {
				await filePreparation?.discardFinalized(finalizedFiles)
			}
			throw error
		}
		return .captured(prepared.register.id)
	}

	private func discardStaged(_ staged: StagedFileCapture?) async {
		guard let staged, let filePreparation else { return }
		await filePreparation.discardStaged(staged)
	}
}
