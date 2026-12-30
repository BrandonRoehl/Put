import Foundation
@testable import Put

enum SyncTestError: Error, Equatable {
    case setupFailed
    case uploadFailed
}

final class SyncTestTransport: ProjectionTransport {
    var remoteSnapshot: ProjectionSnapshot
    private(set) var uploads: [ProjectionSnapshot] = []
    private(set) var snapshotReads = 0
    private(set) var stopCount = 0
    var failUpload = false

    init(
        remoteSnapshot: ProjectionSnapshot = ProjectionSnapshot(registerBins: [], registers: [])
    ) {
        self.remoteSnapshot = remoteSnapshot
    }

    func upload(_ snapshot: ProjectionSnapshot) throws {
        if failUpload { throw SyncTestError.uploadFailed }
        uploads.append(snapshot)
        remoteSnapshot = snapshot
    }

    func currentSnapshot() throws -> ProjectionSnapshot {
        snapshotReads += 1
        return remoteSnapshot
    }

    func stop() {
        stopCount += 1
    }
}

final class SyncTestTransportFactory {
    private(set) var transports: [SyncTestTransport] = []
    var failSetup = false
    var initialRemote: ProjectionSnapshot?
    var configure: ((SyncTestTransport) -> Void)?

    func make() throws -> SyncTestTransport {
        if failSetup { throw SyncTestError.setupFailed }
        let transport = SyncTestTransport(
            remoteSnapshot: initialRemote ?? ProjectionSnapshot(registerBins: [], registers: [])
        )
        configure?(transport)
        transports.append(transport)
        return transport
    }
}

final class FakeCloudAccountChecker: CloudAccountChecking {
    var availability: CloudAccountAvailability
    var checkGate: RefreshGate?
    private(set) var checkCount = 0

    init(availability: CloudAccountAvailability = .available) {
        self.availability = availability
    }

    func checkAvailability() async -> CloudAccountAvailability {
        checkCount += 1
        if let checkGate {
            await checkGate.hold()
        }
        return availability
    }
}

enum SyncTestFixtures {
    static func makeModel(
        store: any PutStore,
        factory: SyncTestTransportFactory? = nil,
        checker: FakeCloudAccountChecker? = nil,
        converter: any ProjectionConverting = ProjectionConverter(),
        onRemoteChange: @escaping () -> Void = {}
    ) -> (SyncSettingsModel, SyncProjectionController) {
        let factory = factory ?? SyncTestTransportFactory()
        let checker = checker ?? FakeCloudAccountChecker()
        let controller = SyncProjectionController(
            store: store,
            makeTransport: { try factory.make() },
            converter: converter
        )
        let model = SyncSettingsModel(
            store: store,
            controller: controller,
            accountChecker: checker,
            onRemoteChange: onRemoteChange
        )
        return (model, controller)
    }

    static func textRegister(
        id: UUID = UUID(),
        on boardID: UUID = RegisterBinIdentifiers.clipboardHistory,
        text: String,
        at date: Date
    ) -> RegisterSnapshot {
        RegisterSnapshot(
            id: id,
            registerBinID: boardID,
            kind: .text,
            text: text,
            isSyncEligible: true,
            captureTime: date,
            entryTime: date,
            updatedAt: date
        )
    }
}
