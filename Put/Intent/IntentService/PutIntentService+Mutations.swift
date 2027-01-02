import Foundation

extension PutIntentService {
	/// Moves an accessible Register to an accessible RegisterBin using the canonical
	/// store move operation: entry time refreshes, capture time is preserved,
	/// Clipboard History capacity is enforced, and moving to the same RegisterBin is
	/// idempotent success. Refresh hooks run only after a successful move.
	@discardableResult
	func moveRegister(
		id: UUID,
		toRegisterBin destinationID: UUID,
		at date: Date
	) throws -> RegisterSnapshot {
		guard let register = try accessibleRegister(id: id) else {
			throw PutIntentError.registerNotFound(id)
		}
		_ = try accessibleRegisterBin(id: destinationID)
		let moved: RegisterSnapshot?
		do {
			moved = try store.moveRegister(
				id: register.id,
				toRegisterBin: destinationID,
				at: date
			)
		} catch is CancellationError {
			throw CancellationError()
		} catch let error as PutIntentError {
			throw error
		} catch let error as PutStoreError {
			switch error {
			case .registerNotFound(let missingID):
				throw PutIntentError.registerNotFound(missingID)
			case .registerBinNotFound(let missingID):
				throw PutIntentError.registerBinNotFound(missingID)
			case .invalidHistoryCapacity:
				throw PutIntentError.storageFailure
			}
		} catch {
			throw PutIntentError.storageFailure
		}
		guard let moved else {
			throw PutIntentError.registerNotFound(id)
		}
		notifyStoreMutated()
		return moved
	}

	/// Creates a sync-eligible Text Register through canonical admission.
	///
	/// Blank or whitespace-only text is rejected. The target RegisterBin defaults to
	/// Clipboard History; Clipboard History capacity eviction applies on save.
	func createTextRegister(
		text: String,
		registerBinID: UUID? = nil
	) throws -> RegisterSnapshot {
		guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
		else {
			throw PutIntentError.blankText
		}
		let target = try createTargetRegisterBin(id: registerBinID)
		let snapshot = PasteboardSnapshot.plainText(text)
		return try createRegister(
			kind: .text,
			text: text,
			snapshot: snapshot,
			registerBin: target
		)
	}

	/// Creates a sync-eligible Link Register from an absolute URL with a scheme.
	func createLinkRegister(
		url: URL,
		registerBinID: UUID? = nil
	) throws -> RegisterSnapshot {
		try createLinkRegister(
			urlString: url.absoluteString,
			registerBinID: registerBinID
		)
	}

	/// Creates a sync-eligible Link Register from URL text after strict validation.
	///
	/// Blank, relative, file, and malformed/unsupported URLs are rejected. The
	/// target RegisterBin defaults to Clipboard History.
	func createLinkRegister(
		urlString: String,
		registerBinID: UUID? = nil
	) throws -> RegisterSnapshot {
		let validatedURLString = try Self.validatedLinkURLString(urlString)
		let target = try createTargetRegisterBin(id: registerBinID)
		let snapshot = PasteboardSnapshot(
			items: [
				PasteboardItemSnapshot(
					representations: [
						PasteboardRepresentationSnapshot(
							type: PasteboardTypeName.url,
							data: Data(validatedURLString.utf8)
						)
					]
				)
			]
		)
		return try createRegister(
			kind: .link,
			text: validatedURLString,
			snapshot: snapshot,
			registerBin: target
		)
	}

	private func createTargetRegisterBin(id: UUID?) throws
		-> RegisterBinSnapshot
	{
		try accessibleRegisterBin(
			id: id ?? RegisterBinIdentifiers.clipboardHistory
		)
	}

	private func createRegister(
		kind: RegisterKind,
		text: String,
		snapshot: PasteboardSnapshot,
		registerBin: RegisterBinSnapshot
	) throws -> RegisterSnapshot {
		let snapshotPayload: Data
		do {
			snapshotPayload = try JSONEncoder().encode(snapshot)
		} catch is CancellationError {
			throw CancellationError()
		} catch {
			throw PutIntentError.storageFailure
		}
		let timestamp = now()
		let register = RegisterSnapshot(
			id: UUID(),
			registerBinID: registerBin.id,
			kind: kind,
			text: text,
			snapshotPayload: snapshotPayload,
			isSyncEligible: kind.supportsSync,
			captureTime: timestamp,
			entryTime: timestamp,
			updatedAt: timestamp
		)
		do {
			let prepared = PreparedRegisterWrite(
				register: register,
				searchableText: register.searchableText(
					capturedSnapshot: snapshot,
					localMetadata: nil
				)
			)
			guard
				RegisterByteAccounting.persistedBytes(for: prepared) <= byteCap
			else {
				throw PutIntentError.registerTooLarge
			}
			try store.saveRegister(prepared)
		} catch is CancellationError {
			throw CancellationError()
		} catch let error as PutIntentError {
			throw error
		} catch {
			throw PutIntentError.storageFailure
		}
		notifyStoreMutated()
		return register
	}

	private static func validatedLinkURLString(_ raw: String) throws -> String {
		let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !trimmed.isEmpty else { throw PutIntentError.blankURL }
		guard let url = URL(string: trimmed), let scheme = url.scheme,
			!scheme.isEmpty
		else {
			let decoded = trimmed.removingPercentEncoding ?? trimmed
			if decoded.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
				throw PutIntentError.blankURL
			}
			throw PutIntentError.relativeURL
		}
		guard !url.isFileURL, scheme.lowercased() != "file" else {
			throw PutIntentError.fileURLNotAllowed
		}
		guard RegisterKindClassifier.isSingleAbsoluteURL(trimmed) else {
			throw PutIntentError.invalidURL
		}
		return url.absoluteString
	}
}
