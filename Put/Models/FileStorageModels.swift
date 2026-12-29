import Foundation

/// Storage policy for file and image captures. Device-local, future captures only.
enum FileStorageMode: String, Codable, Equatable, Sendable {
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
enum FileReferenceKind: Codable, Equatable, Sendable {
    case securityScopedBookmark(Data)
    case managedCopy(relativePath: String)
}

/// Device-local metadata for one file URL occurrence in a snapshot.
struct FileReferenceMetadata: Codable, Equatable, Sendable {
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
struct LocalRegisterMetadata: Codable, Equatable, Sendable {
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
struct MissingFileReference: Equatable, Hashable, Sendable {
    var index: Int
    var displayName: String
}

/// One file URL occurrence within a complete pasteboard snapshot.
struct PasteboardFileOccurrence: Equatable, Sendable {
    var itemIndex: Int
    var representationIndex: Int
    var elementIndex: Int
    var url: URL
}

enum FileReferenceError: Error, Equatable {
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

/// Single source for file display-name fallbacks across metadata, relinking, and card previews.
enum FileDisplayName {
    static func displayName(for url: URL, usePathWhenUnnamed: Bool = false) -> String {
        let name = url.lastPathComponent
        guard name.isEmpty || name == "/" else { return name }
        if usePathWhenUnnamed, !url.path.isEmpty { return url.path }
        return "File"
    }

    static func displayName(for url: URL?) -> String {
        guard let url else { return "File" }
        return displayName(for: url)
    }
}

extension RegisterSnapshot {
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
        return capturedSnapshot?.fileOccurrences.map {
            FileDisplayName.displayName(for: $0.url, usePathWhenUnnamed: true)
        } ?? []
    }
}
