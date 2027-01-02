import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// Register card drag payload: keeps the internal Put payload for RegisterBin tab drops
/// while exposing exported image files as `public.file-url` file representations.
nonisolated struct RegisterDragPayload: Transferable, Sendable {
	let register: RegisterSnapshot
	let internalPayload: PutDragPayload
	let provider: RegisterDragProvider

	init(
		register: RegisterSnapshot,
		imageExporter: (any ImageFileExporting)? = nil
	) {
		self.init(
			register: register,
			internalPayload: .register(register.id),
			imageExporter: imageExporter
		)
	}

	init(
		register: RegisterSnapshot,
		internalPayload: PutDragPayload,
		imageExporter: (any ImageFileExporting)? = nil
	) {
		self.register = register
		self.internalPayload = internalPayload
		self.provider = RegisterDragProvider(imageExporter: imageExporter)
	}

	init(register: RegisterSnapshot, provider: RegisterDragProvider) {
		self.init(
			register: register,
			internalPayload: .register(register.id),
			provider: provider
		)
	}

	init(
		register: RegisterSnapshot,
		internalPayload: PutDragPayload,
		provider: RegisterDragProvider
	) {
		self.register = register
		self.internalPayload = internalPayload
		self.provider = provider
	}

	static var transferRepresentation: some TransferRepresentation {
		ProxyRepresentation { payload in
			payload.internalPayload
		}
		DataRepresentation(exportedContentType: .flatRTFD) { payload in
			guard
				let data = payload.richTextData(
					for: PasteboardTypeName.rtfdTypes
				)
			else {
				throw RegisterDragExportError.exportFailed
			}
			return data
		}
		.exportingCondition {
			$0.richTextData(for: PasteboardTypeName.rtfdTypes) != nil
		}
		DataRepresentation(exportedContentType: .rtf) { payload in
			guard
				let data = payload.richTextData(
					for: PasteboardTypeName.rtfTypes
				)
			else {
				throw RegisterDragExportError.exportFailed
			}
			return data
		}
		.exportingCondition {
			$0.richTextData(for: PasteboardTypeName.rtfTypes) != nil
		}
		DataRepresentation(exportedContentType: .html) { payload in
			guard
				let data = payload.richTextData(
					for: PasteboardTypeName.htmlTypes
				)
			else {
				throw RegisterDragExportError.exportFailed
			}
			return data
		}
		.exportingCondition {
			$0.richTextData(for: PasteboardTypeName.htmlTypes) != nil
		}
		DataRepresentation(exportedContentType: .utf8PlainText) { payload in
			guard let data = payload.externalTextData else {
				throw RegisterDragExportError.textUnavailable
			}
			return data
		}
		.exportingCondition { $0.externalTextData != nil }
		FileRepresentation(exportedContentType: .fileURL) { payload in
			let url: URL
			do {
				url = try await payload.exportedFileURL()
			} catch is CancellationError {
				throw CancellationError()
			} catch {
				throw RegisterDragExportError.exportFailed
			}
			try Task.checkCancellation()
			guard FileManager.default.fileExists(atPath: url.path) else {
				throw RegisterDragExportError.fileMissing
			}
			return SentTransferredFile(url, allowAccessingOriginalFile: true)
		}
		.exportingCondition { payload in
			payload.supportsExternalFile
		}
	}
}
