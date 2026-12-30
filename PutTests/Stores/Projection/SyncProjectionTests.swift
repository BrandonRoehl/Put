import Foundation
import Testing
@testable import Put

private final class FakeProjectionTransport: ProjectionTransport {
    var uploads: [ProjectionSnapshot] = []
    var stopCount = 0
    var failUpload = false

    func upload(_ snapshot: ProjectionSnapshot) throws {
        if failUpload { throw FakeProjectionError.uploadFailed }
        uploads.append(snapshot)
    }

    func currentSnapshot() throws -> ProjectionSnapshot {
        uploads.last ?? ProjectionSnapshot(registerBins: [], registers: [])
    }

    func stop() {
        stopCount += 1
    }
}

private enum FakeProjectionError: Error {
    case uploadFailed
}

private final class FakeTransportFactory {
    var transports: [FakeProjectionTransport] = []

    func make() -> FakeProjectionTransport {
        let transport = FakeProjectionTransport()
        transports.append(transport)
        return transport
    }
}

struct SyncProjectionTests {
    @Test func lifecycleUploadsEligibleDataAndSurvivesToggles() async throws {
        let store = try StorageFixtures.makeStore()
        try StorageFixtures.seed(store)
        let canonicalContainer = store.container
        let factory = FakeTransportFactory()
        let controller = SyncProjectionController(store: store) { factory.make() }

        #expect(!controller.isEnabled)
        #expect(try controller.projectedSnapshot() == nil)

        try await controller.setEnabled(true)
        #expect(controller.isEnabled)
        let first = try #require(factory.transports.first)
        #expect(first.uploads.count == 1)
        let initial = try #require(first.uploads.last)
        #expect(initial == (try store.projectionSnapshot()))
        #expect(
            initial.registerBins.map(\.id) == [
                RegisterBinIdentifiers.clipboardHistory,
                StorageFixtures.customBoardID,
            ]
        )
        #expect(
            Set(initial.registers.map(\.id)) == [
                StorageFixtures.historyRegisterID,
                StorageFixtures.customRegisterID,
            ]
        )
        #expect(!initial.registers.contains { $0.id == StorageFixtures.localOnlyRegisterID })
        #expect(initial.historyCapacity == 100)
        #expect(store.container === canonicalContainer)
        #expect(try store.registers().count == 3)

        try store.setHistoryCapacity(1_000)
        try await controller.refreshFromStore()
        #expect(first.uploads.count == 2)
        #expect(first.uploads.last?.historyCapacity == 1_000)

        try await controller.setEnabled(false)
        #expect(!controller.isEnabled)
        #expect(first.stopCount == 1)
        #expect(try controller.projectedSnapshot() == nil)

        let newRegisterID = UUID()
        try store.saveRegisterBin(
            RegisterBinSnapshot(
                id: StorageFixtures.customBoardID,
                name: "Work Updated",
                colorName: RegisterBinPalette.blue.rawValue,
                orderIndex: 1,
                updatedAt: StorageFixtures.timestamp.addingTimeInterval(1)
            )
        )
        try store.deleteRegister(id: StorageFixtures.historyRegisterID)
        try store.saveRegister(
            RegisterSnapshot(
                id: newRegisterID,
                registerBinID: StorageFixtures.customBoardID,
                kind: .text,
                text: "captured while disabled",
                isSyncEligible: true,
                captureTime: StorageFixtures.timestamp,
                entryTime: StorageFixtures.timestamp
            )
        )
        try store.setHistoryCapacity(10_000)
        try await controller.refreshFromStore()
        #expect(first.uploads.count == 2)
        #expect(store.container === canonicalContainer)
        #expect(try store.registerBin(id: StorageFixtures.customBoardID)?.name == "Work Updated")
        #expect(try store.register(id: StorageFixtures.historyRegisterID) == nil)
        #expect(try store.register(id: newRegisterID)?.text == "captured while disabled")
        #expect(try store.register(id: StorageFixtures.localOnlyRegisterID) != nil)

        try await controller.setEnabled(true)
        #expect(controller.isEnabled)
        #expect(factory.transports.count == 2)
        let second = factory.transports[1]
        #expect(second.uploads.count == 1)
        let projected = try #require(second.uploads.last)
        let customBoard = projected.registerBins.first { $0.id == StorageFixtures.customBoardID }
        #expect(customBoard?.name == "Work Updated")
        #expect(!projected.registers.contains { $0.id == StorageFixtures.historyRegisterID })
        #expect(
            projected.registers.contains {
                $0.id == newRegisterID
                    && $0.text == "captured while disabled"
                    && $0.registerBinID == StorageFixtures.customBoardID
            }
        )
        #expect(projected.registers.contains { $0.id == StorageFixtures.customRegisterID })
        #expect(!projected.registers.contains { $0.id == StorageFixtures.localOnlyRegisterID })
        #expect(projected.historyCapacity == 10_000)
        #expect(store.container === canonicalContainer)
        #expect(try store.registers().count == 3)
    }

    @Test func enableFailureRevertsToggleAndKeepsCanonicalStore() async throws {
        let store = try StorageFixtures.makeStore()
        try StorageFixtures.seed(store)
        let factory = FakeTransportFactory()
        let controller = SyncProjectionController(store: store) {
            let transport = factory.make()
            transport.failUpload = true
            return transport
        }

        await #expect(throws: FakeProjectionError.uploadFailed) {
            try await controller.setEnabled(true)
        }
        #expect(!controller.isEnabled)
        #expect(factory.transports.first?.stopCount == 1)
        #expect(try store.registers().count == 3)
        #expect(try store.historyCapacity() == 100)
    }
}
