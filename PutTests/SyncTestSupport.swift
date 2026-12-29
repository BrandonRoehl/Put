import Foundation
@testable import Put

enum SyncTestError: Error, Equatable {
    case setupFailed
    case uploadFailed
}

@MainActor
final class SyncTestTransport: ProjectionTransport {
    var remoteSnapshot: ProjectionSnapshot
    private(set) var uploads: [ProjectionSnapshot] = []
    private(set) var stopCount = 0
    var failUpload = false

    init(
        remoteSnapshot: ProjectionSnapshot = ProjectionSnapshot(putboards: [], registers: [])
    ) {
        self.remoteSnapshot = remoteSnapshot
    }

    func upload(_ snapshot: ProjectionSnapshot) throws {
        if failUpload { throw SyncTestError.uploadFailed }
        uploads.append(snapshot)
        remoteSnapshot = snapshot
    }

    func currentSnapshot() throws -> ProjectionSnapshot {
        remoteSnapshot
    }

    func stop() {
        stopCount += 1
    }
}

@MainActor
final class SyncTestTransportFactory {
    private(set) var transports: [SyncTestTransport] = []
    var failSetup = false
    var initialRemote: ProjectionSnapshot?
    var configure: ((SyncTestTransport) -> Void)?

    func make() throws -> SyncTestTransport {
        if failSetup { throw SyncTestError.setupFailed }
        let transport = SyncTestTransport(
            remoteSnapshot: initialRemote ?? ProjectionSnapshot(putboards: [], registers: [])
        )
        configure?(transport)
        transports.append(transport)
        return transport
    }
}

@MainActor
final class FakeCloudAccountChecker: CloudAccountChecking {
    var availability: CloudAccountAvailability
    private(set) var checkCount = 0

    init(availability: CloudAccountAvailability = .available) {
        self.availability = availability
    }

    func checkAvailability() async -> CloudAccountAvailability {
        checkCount += 1
        return availability
    }
}

@MainActor
enum SyncTestFixtures {
    static func makeModel(
        store: any PutStore,
        factory: SyncTestTransportFactory? = nil,
        checker: FakeCloudAccountChecker? = nil,
        onRemoteChange: @escaping () -> Void = {}
    ) -> (SyncSettingsModel, SyncProjectionController) {
        let factory = factory ?? SyncTestTransportFactory()
        let checker = checker ?? FakeCloudAccountChecker()
        let controller = SyncProjectionController(store: store) { try factory.make() }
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
        on boardID: UUID = PutboardIdentifiers.clipboardHistory,
        text: String,
        at date: Date
    ) -> RegisterSnapshot {
        RegisterSnapshot(
            id: id,
            putboardID: boardID,
            kind: .text,
            text: text,
            isSyncEligible: true,
            captureTime: date,
            entryTime: date,
            updatedAt: date
        )
    }
}
