import Foundation

@testable import Put

/// `@unchecked Sendable` invariant: all mutable state is guarded by `lock`.
nonisolated final class FakeImageFileExporter: ImageFileExporting, @unchecked Sendable {
    private let lock = NSLock()
    private var result: Result<[Int: URL], Error>
    private var requests: [UUID] = []
    private var entryWasMainThread: [Bool] = []

    init(result: Result<[Int: URL], Error> = .success([:])) {
        self.result = result
    }

    func setResult(_ newResult: Result<[Int: URL], Error>) {
        lock.withLock { result = newResult }
    }

    @concurrent
    func exportImageFiles(for register: RegisterSnapshot) async throws -> [Int: URL] {
        let result: Result<[Int: URL], Error> = lock.withLock {
            requests.append(register.id)
            entryWasMainThread.append(Thread.isMainThread)
            return self.result
        }
        return try result.get()
    }

    var callCount: Int {
        lock.withLock { requests.count }
    }

    var requestedRegisterIDs: [UUID] {
        lock.withLock { requests }
    }

    var entryMainThreadFlags: [Bool] {
        lock.withLock { entryWasMainThread }
    }
}

/// `@unchecked Sendable` invariant: all mutable state is guarded by `lock`.
nonisolated final class GatedImageFileExporter: ImageFileExporting, @unchecked Sendable {
    private let lock = NSLock()
    private var pending: CheckedContinuation<[Int: URL], Error>?
    private var waiters: [CheckedContinuation<Void, Never>] = []

    @concurrent
    func exportImageFiles(for register: RegisterSnapshot) async throws -> [Int: URL] {
        try await withCheckedThrowingContinuation { continuation in
            lock.withLock {
                pending = continuation
                let observers = waiters
                waiters.removeAll()
                observers.forEach { $0.resume() }
            }
        }
    }

    func waitForRequest() async {
        await withCheckedContinuation { continuation in
            let isPending: Bool = lock.withLock {
                if pending != nil { return true }
                waiters.append(continuation)
                return false
            }
            if isPending {
                continuation.resume()
            }
        }
    }

    func finish(with urls: [Int: URL]) {
        let continuation = lock.withLock { () -> CheckedContinuation<[Int: URL], Error>? in
            let current = pending
            pending = nil
            return current
        }
        continuation?.resume(returning: urls)
    }
}

struct FakeImageExportError: Error, Equatable {}

enum ImageExportFixtures {
    static let base = CaptureTestSupport.baseTime
    static let pngBytes = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A])
    static let jpegBytes = Data([0xFF, 0xD8, 0xFF, 0xE0])
    static let heicBytes = Data([0x00, 0x00, 0x00, 0x18, 0x66, 0x74])
    static let heifBytes = Data([0x00, 0x00, 0x00, 0x1C, 0x66, 0x74])
    static let tiffBytes = Data([0x49, 0x49, 0x2A, 0x00])

    static func item(_ representations: [(String, Data)]) -> PasteboardItemSnapshot {
        PasteboardItemSnapshot(
            representations: representations.map {
                PasteboardRepresentationSnapshot(type: $0.0, data: $0.1)
            }
        )
    }

    static func pngItem(_ bytes: Data = pngBytes) -> PasteboardItemSnapshot {
        item([(PasteboardTypeName.png, bytes)])
    }

    static func register(
        id: UUID = UUID(),
        kind: RegisterKind = .image,
        snapshot: PasteboardSnapshot?,
        text: String? = nil
    ) throws -> RegisterSnapshot {
        RegisterSnapshot(
            id: id,
            registerBinID: RegisterBinIdentifiers.clipboardHistory,
            kind: kind,
            text: text,
            snapshotPayload: try snapshot.map { try JSONEncoder().encode($0) },
            isSyncEligible: kind.supportsSync,
            captureTime: base,
            entryTime: base,
            updatedAt: base
        )
    }

    static func makeExporter() throws -> (root: URL, exporter: LocalImageFileExporter) {
        let root = try FileTestFixtures.makeTempDirectory("ImageExports")
        return (root, LocalImageFileExporter(rootURL: root))
    }
}
