import Foundation

/// Storage policy for file and image captures. Device-local, future captures only.
nonisolated enum FileStorageMode: String, Codable, Equatable, Sendable {
    case reference
    case storeCopies

    static let settingKey = "fileStorageMode"

    var displayName: String {
        switch self {
        case .reference:
            "Reference files on disk"
        case .storeCopies:
            "Store copies in Put"
        }
    }
}

/// How one captured file URL is persisted.
nonisolated enum FileReferenceKind: Codable, Equatable, Sendable {
    case securityScopedBookmark(Data)
    case managedCopy(relativePath: String)
}

/// Device-local metadata for one file URL occurrence in a snapshot.
nonisolated struct FileReferenceMetadata: Codable, Equatable, Sendable {
    var itemIndex: Int
    var representationIndex: Int
    var elementIndex: Int
    var displayName: String
    var originalPath: String
    var kind: FileReferenceKind
    var managedByteCount: Int

    init(
        itemIndex: Int,
        representationIndex: Int,
        elementIndex: Int,
        displayName: String,
        originalPath: String,
        kind: FileReferenceKind,
        managedByteCount: Int = 0
    ) {
        self.itemIndex = itemIndex
        self.representationIndex = representationIndex
        self.elementIndex = elementIndex
        self.displayName = displayName
        self.originalPath = originalPath
        self.kind = kind
        self.managedByteCount = managedByteCount
    }
}

/// Device-local file metadata persisted alongside a Register.
nonisolated struct LocalRegisterMetadata: Codable, Equatable, Sendable {
    var storageMode: FileStorageMode
    var files: [FileReferenceMetadata]

    init(storageMode: FileStorageMode, files: [FileReferenceMetadata] = []) {
        self.storageMode = storageMode
        self.files = files
    }

    var managedByteCount: Int {
        files.reduce(0) { $0 + $1.managedByteCount }
    }

    var fileDisplayNames: [String] {
        files.map(\.displayName)
    }

    var searchableText: String {
        fileDisplayNames.joined(separator: "\n")
    }
}

/// One missing file reference shown in the card and used for one-at-a-time relinking.
nonisolated struct MissingFileReference: Equatable, Hashable, Sendable {
    var index: Int
    var displayName: String
}

/// One file URL occurrence within a complete pasteboard snapshot.
nonisolated struct PasteboardFileOccurrence: Equatable, Sendable {
    var itemIndex: Int
    var representationIndex: Int
    var elementIndex: Int
    var url: URL
}

nonisolated enum FileReferenceError: Error, Equatable {
    case missingReference
    case missingSource
    case missingSnapshot
    case registerNotFound
    case storageFailed
    case tooLarge
}

extension PutStore {
    /// Device-local file storage mode, defaulting to reference-on-disk.
    func fileStorageMode() throws -> FileStorageMode {
        guard let raw = try setting(forKey: FileStorageMode.settingKey) else {
            return .reference
        }
        return FileStorageMode(rawValue: raw) ?? .reference
    }

    func setFileStorageMode(_ mode: FileStorageMode) throws {
        try setSetting(mode.rawValue, forKey: FileStorageMode.settingKey)
    }
}

nonisolated extension RegisterSnapshot {
    var localMetadata: LocalRegisterMetadata? {
        guard let localMetadataPayload else { return nil }
        return try? JSONDecoder().decode(LocalRegisterMetadata.self, from: localMetadataPayload)
    }

    var localFileReferences: [FileReferenceMetadata] {
        localMetadata?.files ?? []
    }

    var managedByteCount: Int {
        localMetadata?.managedByteCount ?? 0
    }

    /// Display names from stored metadata, falling back to snapshot file names.
    var fileDisplayNames: [String] {
        if let metadata = localMetadata, !metadata.files.isEmpty {
            return metadata.fileDisplayNames
        }
        return capturedSnapshot?.fileOccurrences.map { Self.displayName(for: $0.url) } ?? []
    }

    private static func displayName(for url: URL) -> String {
        let name = url.lastPathComponent
        return name.isEmpty || name == "/" ? (url.path.isEmpty ? "File" : url.path) : name
    }
}
