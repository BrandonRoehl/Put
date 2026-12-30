import CoreTransferable
import Foundation
import UniformTypeIdentifiers

nonisolated enum RegisterDragExportError: Error, Equatable, Sendable {
    case exportFailed
    case noExportedImageFile
    case fileMissing
    case textUnavailable
}

/// Off-MainActor seam that resolves external drag files through the shared image exporter.
nonisolated struct RegisterDragProvider: Sendable {
    let imageExporter: (any ImageFileExporting)?
    let fileResolver: (any CommitFileResolving)?

    init(imageExporter: (any ImageFileExporting)? = nil, fileResolver: (any CommitFileResolving)? = nil) {
        self.imageExporter = imageExporter
        self.fileResolver = fileResolver
    }

    /// Deterministic exported file URLs for an image Register, sorted by item index.
    /// Non-image Registers never invoke the exporter.
    @concurrent
    func exportedImageFileURLs(for register: RegisterSnapshot) async throws -> [URL] {
        guard register.kind == .image else { return [] }
        guard let imageExporter else { return [] }
        try Task.checkCancellation()
        let exported = try await imageExporter.exportImageFiles(for: register)
        try Task.checkCancellation()
        return exported
            .sorted { $0.key < $1.key }
            .map(\.value)
            .filter(\.isFileURL)
    }
}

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

    var isSingleRegister: Bool {
        if case .registers(let ids) = internalPayload.kind { return ids.count == 1 }
        if case .register = internalPayload.kind { return true }
        return false
    }

    var singleItem: PasteboardItemSnapshot? {
        guard isSingleRegister, let snapshot = register.capturedSnapshot, snapshot.items.count == 1 else {
            return nil
        }
        return snapshot.items[0]
    }

    func richTextData(for types: [String]) -> Data? {
        guard register.kind == .richText, register.localMetadata?.files.isEmpty != false else { return nil }
        return singleItem?.data(forTypes: types)
    }

    var externalTextData: Data? {
        guard isSingleRegister, register.kind == .text || register.kind == .richText,
            register.localMetadata?.files.isEmpty != false else { return nil }
        if let snapshot = register.capturedSnapshot {
            guard snapshot.items.count == 1 else { return nil }
            guard let text = snapshot.items[0].plainTextRepresentationString else { return nil }
            return Data(text.utf8)
        }
        guard register.snapshotPayload == nil, let text = register.text else { return nil }
        return Data(text.utf8)
    }

    var supportsExternalFile: Bool {
        if register.kind == .image { return provider.imageExporter != nil }
        guard register.kind == .files, let item = singleItem else { return false }
        return item.fileURLs.count == 1
            && (register.localMetadata?.files.isEmpty != false || provider.fileResolver != nil)
    }

    @concurrent
    func exportedFileURL() async throws -> URL {
        if register.kind == .image {
            guard let url = try await exportedImageFileURLs().first else {
                throw RegisterDragExportError.noExportedImageFile
            }
            return url
        }
        try Task.checkCancellation()
        let snapshot: PasteboardSnapshot?
        if register.localMetadata?.files.isEmpty == false {
            snapshot = await provider.fileResolver?.resolvedCommitSnapshot(for: register)
        } else {
            snapshot = register.capturedSnapshot
        }
        try Task.checkCancellation()
        guard let snapshot, snapshot.items.count == 1,
            snapshot.items[0].fileURLs.count == 1,
            let url = snapshot.items[0].fileURLs.first else {
            throw RegisterDragExportError.fileMissing
        }
        return url
    }

    /// Exposes all deterministic exported image file URLs for this drag's Register.
    @concurrent
    func exportedImageFileURLs() async throws -> [URL] {
        try await provider.exportedImageFileURLs(for: register)
    }

    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation { payload in
            payload.internalPayload
        }
        DataRepresentation(exportedContentType: .flatRTFD) { payload in
            guard let data = payload.richTextData(for: PasteboardTypeName.rtfdTypes) else {
                throw RegisterDragExportError.exportFailed
            }
            return data
        }
        .exportingCondition { $0.richTextData(for: PasteboardTypeName.rtfdTypes) != nil }
        DataRepresentation(exportedContentType: .rtf) { payload in
            guard let data = payload.richTextData(for: PasteboardTypeName.rtfTypes) else {
                throw RegisterDragExportError.exportFailed
            }
            return data
        }
        .exportingCondition { $0.richTextData(for: PasteboardTypeName.rtfTypes) != nil }
        DataRepresentation(exportedContentType: .html) { payload in
            guard let data = payload.richTextData(for: PasteboardTypeName.htmlTypes) else {
                throw RegisterDragExportError.exportFailed
            }
            return data
        }
        .exportingCondition { $0.richTextData(for: PasteboardTypeName.htmlTypes) != nil }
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
