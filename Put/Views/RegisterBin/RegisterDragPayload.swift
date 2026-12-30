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

    init(imageExporter: (any ImageFileExporting)? = nil) {
        self.imageExporter = imageExporter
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

    var externalTextData: Data? {
        guard register.kind == .text else { return nil }
        if case .registers(let ids) = internalPayload.kind, ids.count != 1 { return nil }
        if let snapshot = register.capturedSnapshot {
            guard snapshot.items.count == 1 else { return nil }
            guard let text = snapshot.items[0].plainTextRepresentationString else { return nil }
            return Data(text.utf8)
        }
        guard register.snapshotPayload == nil, let text = register.text else { return nil }
        return Data(text.utf8)
    }

    var supportsExternalFile: Bool {
        register.kind == .image && provider.imageExporter != nil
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
        DataRepresentation(exportedContentType: .utf8PlainText) { payload in
            guard let data = payload.externalTextData else {
                throw RegisterDragExportError.textUnavailable
            }
            return data
        }
        .exportingCondition { $0.externalTextData != nil }
        FileRepresentation(exportedContentType: .fileURL) { payload in
            let urls: [URL]
            do {
                urls = try await payload.exportedImageFileURLs()
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                throw RegisterDragExportError.exportFailed
            }
            try Task.checkCancellation()
            guard let url = urls.first else {
                throw RegisterDragExportError.noExportedImageFile
            }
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
