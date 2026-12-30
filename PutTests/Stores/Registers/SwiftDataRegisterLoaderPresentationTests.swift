import AppKit
import CoreGraphics
import Foundation
import SwiftData
import Testing

@testable import Put

/// `@unchecked Sendable`: counters and event lists are lock-guarded; the semaphore
/// gates are only used to hold synchronous presentation builds at deterministic
/// test suspension points, and listeners are immutable after initialization.
nonisolated final class PresentationBuildWitness: @unchecked Sendable {
    private let lock = NSLock()
    private var active = 0
    private var maxActive = 0
    private var started: [UUID] = []
    private var finished: [UUID] = []
    private var mainThreadFlags: [Bool] = []
    private let allBuildsGate: DispatchSemaphore?
    private let blockedID: UUID?
    private let blockedIDGate: DispatchSemaphore?
    private let eventLog: PresentationEventLog?
    private let fixedNow: Date?

    init(
        blockAllBuilds: Bool = false,
        blockedID: UUID? = nil,
        eventLog: PresentationEventLog? = nil,
        fixedNow: Date? = nil
    ) {
        self.allBuildsGate = blockAllBuilds ? DispatchSemaphore(value: 0) : nil
        self.blockedID = blockedID
        self.blockedIDGate = blockedID == nil ? nil : DispatchSemaphore(value: 0)
        self.eventLog = eventLog
        self.fixedNow = fixedNow
    }

    var startedCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return started.count
    }

    var finishedCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return finished.count
    }

    var maxConcurrent: Int {
        lock.lock()
        defer { lock.unlock() }
        return maxActive
    }

    var startedIDs: [UUID] {
        lock.lock()
        defer { lock.unlock() }
        return started
    }

    var finishedIDs: [UUID] {
        lock.lock()
        defer { lock.unlock() }
        return finished
    }

    var observedMainThreadFlags: [Bool] {
        lock.lock()
        defer { lock.unlock() }
        return mainThreadFlags
    }

    func releaseAll(count: Int) {
        for _ in 0..<count {
            allBuildsGate?.signal()
        }
    }

    func releaseBlockedID() {
        blockedIDGate?.signal()
    }

    @Sendable func build(
        register: RegisterSnapshot,
        missingReferences: [MissingFileReference]
    ) -> LoadedRegister {
        lock.lock()
        active += 1
        maxActive = max(maxActive, active)
        started.append(register.id)
        mainThreadFlags.append(Thread.isMainThread)
        lock.unlock()

        eventLog?.record("build:\(register.id.uuidString)")

        if allBuildsGate != nil {
            allBuildsGate?.wait()
        }
        if let blockedID, register.id == blockedID {
            blockedIDGate?.wait()
        }

        let loaded =
            if let fixedNow {
                RegisterCardPresentationBuilder.make(
                    register: register,
                    missingReferences: missingReferences,
                    now: fixedNow
                )
            } else {
                RegisterCardPresentationBuilder.make(
                    register: register,
                    missingReferences: missingReferences
                )
            }

        lock.lock()
        active -= 1
        finished.append(register.id)
        lock.unlock()
        return loaded
    }
}

/// `@unchecked Sendable`: the event list is append-only behind a lock.
nonisolated final class PresentationEventLog: @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [String] = []

    func record(_ event: String) {
        lock.lock()
        recorded.append(event)
        lock.unlock()
    }

    var events: [String] {
        lock.lock()
        defer { lock.unlock() }
        return recorded
    }
}

/// `@unchecked Sendable`: call count is lock-guarded and cancellation is requested on
/// the calling task, matching the production file-reference adapter's serial use.
nonisolated final class PresentationFileCheckWitness: MissingReferenceChecking,
    @unchecked Sendable
{
    private let lock = NSLock()
    private var count = 0
    private let cancelOnCall: Int?
    private let eventLog: PresentationEventLog?

    init(cancelOnCall: Int? = nil, eventLog: PresentationEventLog? = nil) {
        self.cancelOnCall = cancelOnCall
        self.eventLog = eventLog
    }

    var callCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }

    func missingReferences(for register: RegisterSnapshot) -> [MissingFileReference] {
        lock.lock()
        count += 1
        let current = count
        lock.unlock()

        eventLog?.record("file:\(register.id.uuidString)")
        if cancelOnCall == current {
            withUnsafeCurrentTask { $0?.cancel() }
        }
        return []
    }
}

struct SwiftDataRegisterLoaderPresentationTests {
    private let base = CaptureTestSupport.baseTime
    private let historyID = RegisterBinIdentifiers.clipboardHistory
    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeStore() throws -> SwiftDataPutStore {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        return store
    }

    private func saveText(
        _ text: String,
        time: TimeInterval,
        sourceAppBundleID: String? = nil,
        sourceAppName: String? = nil,
        in store: SwiftDataPutStore
    ) throws -> RegisterSnapshot {
        let date = base.addingTimeInterval(time)
        let snapshot = RegisterSnapshot(
            id: UUID(),
            registerBinID: historyID,
            kind: .text,
            text: text,
            sourceAppBundleID: sourceAppBundleID,
            sourceAppName: sourceAppName,
            isSyncEligible: true,
            captureTime: date,
            entryTime: date,
            updatedAt: date
        )
        try store.saveRegister(snapshot)
        return snapshot
    }

    private func waitUntil(_ condition: () -> Bool) async {
        for _ in 0..<10_000 {
            if condition() { return }
            await Task.yield()
        }
    }

    private func expectSamePresentation(
        _ actual: LoadedRegister,
        _ expected: LoadedRegister
    ) {
        #expect(actual.snapshot == expected.snapshot)
        #expect(actual.presentation.metadata == expected.presentation.metadata)
        #expect(actual.presentation.missingReferences == expected.presentation.missingReferences)
        #expect(actual.presentation.sourceAppTint == expected.presentation.sourceAppTint)
        #expect(actual.presentation.captureTimeText == expected.presentation.captureTimeText)
        #expect(actual.presentation.plainPreviewText == expected.presentation.plainPreviewText)
        #expect(
            actual.presentation.richText.map { String($0.characters) }
                == expected.presentation.richText.map { String($0.characters) }
        )
        #expect((actual.presentation.image != nil) == (expected.presentation.image != nil))
        #expect(
            actual.presentation.sourceAppIcon.image.size
                == expected.presentation.sourceAppIcon.image.size
        )
        #expect(
            actual.presentation.mixedItems.map(previewDescriptor)
                == expected.presentation.mixedItems.map(previewDescriptor)
        )
        #expect(
            actual.presentation.previewItems.map(previewDescriptor)
                == expected.presentation.previewItems.map(previewDescriptor)
        )
    }

    private func previewDescriptor(_ item: RegisterCardDecodedPreviewItem) -> String {
        switch item {
        case .text(let text):
            return "text:\(text)"
        case .richText(let attributed, let plainText):
            return "rich:\(String(attributed.characters)):\(plainText)"
        case .link(let text):
            return "link:\(text)"
        case .image(let image):
            return "image:\(image == nil ? "nil" : "present")"
        case .file(let name, let isZip, let isMissing, let missingReferenceIndex):
            return "file:\(name):\(isZip):\(isMissing):\(missingReferenceIndex.map(String.init) ?? "nil")"
        }
    }

    private func previewDescriptor(_ item: RegisterPreviewContentItem) -> String {
        switch item {
        case .text(let text):
            return "text:\(text)"
        case .richText(let attributed, let plainText):
            return "rich:\(String(attributed.characters)):\(plainText)"
        case .link(let text):
            return "link:\(text)"
        case .image(let data):
            return "image:\(data?.count ?? 0)"
        case .file(let name, let isZip, let isMissing, let missingReferenceIndex):
            return "file:\(name):\(isZip):\(isMissing):\(missingReferenceIndex.map(String.init) ?? "nil")"
        }
    }

    @Test func presentationBuildsRunConcurrentlyWithinFixedBoundAndPreserveRequestedOrder()
        async throws
    {
        let store = try makeStore()
        var saved: [RegisterSnapshot] = []
        for index in 0..<24 {
            saved.append(
                try saveText("Row \(index)", time: Double(index), in: store)
            )
        }
        let requestedIDs = saved.map(\.id).reversed()
        let witness = PresentationBuildWitness(
            blockAllBuilds: true,
            fixedNow: fixedNow
        )
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            makePresentation: witness.build
        )

        let loadTask = Task {
            try await loader.loadRegisters(ids: Array(requestedIDs))
        }
        await waitUntil {
            witness.startedCount >= SwiftDataRegisterLoader.maxConcurrentPresentations
        }
        let initialStarted = witness.startedCount
        let loadCount = requestedIDs.count
        witness.releaseAll(count: loadCount)
        let loaded = try await loadTask.value

        #expect(SwiftDataRegisterLoader.maxConcurrentPresentations >= 2)
        #expect(initialStarted == SwiftDataRegisterLoader.maxConcurrentPresentations)
        #expect(witness.startedCount == loadCount)
        #expect(witness.maxConcurrent == SwiftDataRegisterLoader.maxConcurrentPresentations)
        #expect(witness.observedMainThreadFlags.allSatisfy { !$0 })
        #expect(loaded.map(\.snapshot.id) == Array(requestedIDs))
        #expect(
            loaded.map(\.snapshot.text)
                == (0..<24).reversed().map { "Row \($0)" }
        )
        #expect(loaded.allSatisfy { $0.presentation.metadata.kindLabel == "Text" })
    }

    @Test func outOfOrderPresentationCompletionPreservesStableIdentityAndOrder() async throws {
        let store = try makeStore()
        let saved = try (0..<6).map { index in
            try saveText("Out of order \(index)", time: Double(index), in: store)
        }
        let ids = saved.map(\.id)
        let blockedID = try #require(ids.first)
        let witness = PresentationBuildWitness(
            blockedID: blockedID,
            fixedNow: fixedNow
        )
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            makePresentation: witness.build
        )

        let loadTask = Task {
            try await loader.loadRegisters(ids: ids)
        }
        await waitUntil {
            witness.finishedCount == ids.count - 1
        }
        let finishedBeforeRelease = witness.finishedIDs
        witness.releaseBlockedID()
        let loaded = try await loadTask.value

        #expect(finishedBeforeRelease.count == ids.count - 1)
        #expect(!finishedBeforeRelease.contains(blockedID))
        #expect(witness.finishedIDs.last == blockedID)
        #expect(loaded.map(\.snapshot.id) == ids)
        for (index, actual) in loaded.enumerated() {
            let expected = RegisterCardPresentationBuilder.make(
                register: saved[index],
                missingReferences: [],
                now: fixedNow
            )
            expectSamePresentation(actual, expected)
        }
    }

    @Test func cancellationStopsSchedulingNewPresentationsAndDiscardsPartialResults() async throws {
        let store = try makeStore()
        var saved: [RegisterSnapshot] = []
        for index in 0..<16 {
            saved.append(try saveText("Cancel \(index)", time: Double(index), in: store))
        }
        let ids = saved.map(\.id)
        let witness = PresentationBuildWitness(
            blockAllBuilds: true,
            fixedNow: fixedNow
        )
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            makePresentation: witness.build
        )

        let loadTask = Task {
            try await loader.loadRegisters(ids: ids)
        }
        await waitUntil {
            witness.startedCount >= SwiftDataRegisterLoader.maxConcurrentPresentations
        }
        let startedBeforeCancel = witness.startedCount
        loadTask.cancel()
        witness.releaseAll(count: ids.count)

        await #expect(throws: CancellationError.self) {
            _ = try await loadTask.value
        }
        #expect(startedBeforeCancel == SwiftDataRegisterLoader.maxConcurrentPresentations)
        #expect(witness.startedCount == SwiftDataRegisterLoader.maxConcurrentPresentations)
        #expect(witness.startedCount < ids.count)
    }

    @Test func fetchModelConversionAndFileChecksCompleteBeforePresentationTasksStart()
        async throws
    {
        let store = try makeStore()
        let saved = try (0..<6).map { index in
            try saveText("Phase \(index)", time: Double(index), in: store)
        }
        let ids = saved.map(\.id)
        let log = PresentationEventLog()
        let checker = PresentationFileCheckWitness(eventLog: log)
        let witness = PresentationBuildWitness(eventLog: log, fixedNow: fixedNow)
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            fileReferences: checker,
            fetchObserver: { observation in
                if observation.purpose == .loadRegisters {
                    log.record("fetch:\(observation.resultCount)")
                }
            },
            makePresentation: witness.build
        )

        let loaded = try await loader.loadRegisters(ids: ids)

        let events = log.events
        #expect(loaded.count == ids.count)
        #expect(events.count == 1 + ids.count + ids.count)
        #expect(events.first == "fetch:\(ids.count)")
        let fileEvents = Array(events.dropFirst().prefix(ids.count))
        let buildEvents = Array(events.suffix(ids.count))
        #expect(fileEvents.allSatisfy { $0.hasPrefix("file:") })
        #expect(buildEvents.allSatisfy { $0.hasPrefix("build:") })
        #expect(Set(fileEvents) == Set(ids.map { "file:\($0.uuidString)" }))
        #expect(Set(buildEvents) == Set(ids.map { "build:\($0.uuidString)" }))
    }

    @Test func cancellationOnLastFileCheckPreventsAllPresentationBuilds() async throws {
        let store = try makeStore()
        let saved = try (0..<5).map { index in
            try saveText("Last Check \(index)", time: Double(index), in: store)
        }
        let checker = PresentationFileCheckWitness(cancelOnCall: saved.count)
        let witness = PresentationBuildWitness(fixedNow: fixedNow)
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            fileReferences: checker,
            makePresentation: witness.build
        )

        await #expect(throws: CancellationError.self) {
            _ = try await Task {
                try await loader.loadRegisters(ids: saved.map(\.id))
            }.value
        }
        #expect(checker.callCount == saved.count)
        #expect(witness.startedCount == 0)
        #expect(witness.finishedCount == 0)
    }

    @Test func parallelPresentationPreservesRichTextImageFileReferencesAndDuplicateSourceApps()
        async throws
    {
        let store = try makeStore()
        let richData = try #require(
            RichTextCodec.encode(
                NSAttributedString(string: "Hello rich"),
                type: .rtf
            )
        )
        let richSnapshot = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.rtf,
                    data: richData
                )
            ])
        ])
        let imageSnapshot = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.png,
                    data: Self.onePixelPNG()
                )
            ])
        ])
        let fileURL = URL(fileURLWithPath: "/tmp/missing-presentation.txt")
        let fileSnapshot = FileTestFixtures.snapshot(files: [fileURL])
        let fileMetadata = LocalRegisterMetadata(
            storageMode: .reference,
            files: [
                FileReferenceMetadata(
                    itemIndex: 0,
                    representationIndex: 0,
                    elementIndex: 0,
                    displayName: "missing-presentation.txt",
                    originalPath: fileURL.path,
                    kind: .securityScopedBookmark(Data("missing-bookmark".utf8))
                )
            ]
        )
        let rich = RegisterSnapshot(
            id: UUID(),
            registerBinID: historyID,
            kind: .richText,
            text: "Hello rich",
            sourceAppBundleID: "com.apple.finder",
            sourceAppName: "Finder",
            snapshotPayload: try JSONEncoder().encode(richSnapshot),
            isSyncEligible: true,
            captureTime: base,
            entryTime: base,
            updatedAt: base
        )
        let image = RegisterSnapshot(
            id: UUID(),
            registerBinID: historyID,
            kind: .image,
            sourceAppBundleID: "com.apple.finder",
            sourceAppName: "Finder",
            snapshotPayload: try JSONEncoder().encode(imageSnapshot),
            isSyncEligible: false,
            captureTime: base.addingTimeInterval(1),
            entryTime: base.addingTimeInterval(1),
            updatedAt: base.addingTimeInterval(1)
        )
        let file = RegisterSnapshot(
            id: UUID(),
            registerBinID: historyID,
            kind: .files,
            text: "missing-presentation.txt",
            sourceAppBundleID: "com.example.missing",
            sourceAppName: "Missing App",
            snapshotPayload: try JSONEncoder().encode(fileSnapshot),
            localMetadataPayload: try JSONEncoder().encode(fileMetadata),
            isSyncEligible: false,
            captureTime: base.addingTimeInterval(2),
            entryTime: base.addingTimeInterval(2),
            updatedAt: base.addingTimeInterval(2)
        )
        let text = try saveText(
            "Plain duplicate app",
            time: 3,
            sourceAppBundleID: "com.apple.finder",
            sourceAppName: "Finder",
            in: store
        )
        for register in [rich, image, file] {
            try store.saveRegister(register)
        }
        let root = try FileTestFixtures.makeTempDirectory("PresentationFiles")
        let fileReferences = LocalFileReferenceService(
            bookmarks: FakeBookmarkProvider(),
            managed: ManagedFileStore(rootURL: root)
        )
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            fileReferences: fileReferences
        )
        let ids = [rich.id, image.id, file.id, text.id]

        let loaded = try await loader.loadRegisters(ids: ids)

        #expect(loaded.map(\.snapshot.id) == ids)
        let loadedRich = loaded[0]
        #expect(loadedRich.presentation.metadata.template == .richText)
        #expect(
            (loadedRich.presentation.richText.map { String($0.characters) } ?? "")
                .contains("Hello rich")
        )
        let loadedImage = loaded[1]
        #expect(loadedImage.presentation.metadata.template == .image)
        #expect(loadedImage.presentation.image != nil)
        let loadedFile = loaded[2]
        #expect(loadedFile.presentation.metadata.template == .files)
        #expect(loadedFile.presentation.metadata.hasMissingReference)
        #expect(
            loadedFile.presentation.missingReferences.map(\.displayName)
                == ["missing-presentation.txt"]
        )
        #expect(
            loadedFile.presentation.previewItems.contains { item in
                if case .file(let name, _, let isMissing, let index) = item {
                    return name == "missing-presentation.txt" && isMissing && index == 0
                }
                return false
            }
        )
        let loadedText = loaded[3]
        #expect(loadedText.presentation.metadata.kindLabel == "Text")
        #expect(loadedRich.presentation.sourceAppTint == loadedImage.presentation.sourceAppTint)
        #expect(loadedRich.presentation.sourceAppTint == loadedText.presentation.sourceAppTint)
        #expect(
            loadedRich.presentation.sourceAppIcon.image
                === loadedImage.presentation.sourceAppIcon.image
        )
        #expect(
            loadedRich.presentation.sourceAppIcon.image
                === loadedText.presentation.sourceAppIcon.image
        )
        #expect(
            loadedRich.presentation.sourceAppIcon.image.size.width > 0
                && loadedRich.presentation.sourceAppIcon.image.size.height > 0
        )
    }

    private static func onePixelPNG() -> Data {
        let width = 1
        let height = 1
        let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = context.makeImage()!
        let rep = NSBitmapImageRep(cgImage: image)
        return rep.representation(using: .png, properties: [:])!
    }
}
