import Foundation
import Testing
@testable import Put

struct SwiftDataProjectionTests {
    @Test func inMemoryProjectionContainsOnlyEligibleRecords() async throws {
        let store = try StorageFixtures.makeStore()
        try StorageFixtures.seed(store)
        let controller = SyncProjectionController(store: store) {
            try SwiftDataProjectionTransport(
                configuration: PutStoreConfiguration.projection(
                    inMemory: true,
                    cloudKitEnabled: false
                )
            )
        }

        try await controller.setEnabled(true)
        let projected = try #require(try controller.projectedSnapshot())
        #expect(projected == (try store.projectionSnapshot()))
        #expect(
            Set(projected.registers.map(\.id)) == [
                StorageFixtures.historyRegisterID,
                StorageFixtures.customRegisterID,
            ]
        )
        #expect(projected.registers.allSatisfy { $0.text != nil })
        #expect(projected.historyCapacity == 100)

        try await controller.refreshFromStore()
        try await controller.refreshFromStore()
        #expect(try controller.projectedSnapshot() == projected)

        try store.setHistoryCapacity(100_000)
        try await controller.refreshFromStore()
        #expect(try controller.projectedSnapshot()?.historyCapacity == 100_000)

        try await controller.setEnabled(false)
        #expect(try controller.projectedSnapshot() == nil)
    }

    @Test func stoppedTransportRejectsUploads() throws {
        let transport = try SwiftDataProjectionTransport(
            configuration: PutStoreConfiguration.projection(
                inMemory: true,
                cloudKitEnabled: false
            )
        )
        transport.stop()
        let snapshot = ProjectionSnapshot(registerBins: [], registers: [])
        #expect(throws: ProjectionTransportError.stopped) {
            try transport.upload(snapshot)
        }
    }
}
