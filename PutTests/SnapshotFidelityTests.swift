import Foundation
import Testing

@testable import Put

@MainActor
struct SnapshotFidelityTests {
    private func opaqueSnapshot(
        _ byteCount: Int = 32,
        includeMarker: Bool = false
    ) -> PasteboardSnapshot {
        let custom = Data((0..<byteCount).map { UInt8($0 % 251) })
        var reps: [PasteboardRepresentationSnapshot] = []
        if includeMarker {
            reps.append(
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.concealedMarker,
                    data: Data("1".utf8)
                )
            )
        }
        reps.append(PasteboardRepresentationSnapshot(type: "com.example.opaque", data: custom))
        reps.append(
            PasteboardRepresentationSnapshot(
                type: PasteboardTypeName.utf8PlainText,
                data: Data("kept".utf8)
            )
        )
        return PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: reps),
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: "com.example.custom", data: Data([1, 2, 3])),
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.utf8PlainText,
                    data: Data("second".utf8)
                ),
            ]),
        ])
    }

    @Test func snapshotCodecPreservesItemsRepresentationsBytesAndOrder() throws {
        let snapshot = opaqueSnapshot(includeMarker: true)
        let data = try JSONEncoder().encode(snapshot)
        let decoded = try JSONDecoder().decode(PasteboardSnapshot.self, from: data)
        #expect(decoded == snapshot)
        #expect(decoded.items.map(\.representations.count) == [3, 2])
        #expect(
            decoded.items[0].representations.map(\.type) == [
                PasteboardTypeName.concealedMarker, "com.example.opaque",
                PasteboardTypeName.utf8PlainText,
            ])
        #expect(
            decoded.items[0].representations[1].data == snapshot.items[0].representations[1].data)
        #expect(decoded.containsType(PasteboardTypeName.concealedMarker))
        #expect(decoded.plainTextProjection == "kept\nsecond")
    }

    @Test func changedPasteboardMidReadDiscardsPartialReadAndRetriesNewest() async throws {
        let harness = try CaptureHarness()
        let newest = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: "com.example.opaque",
                    data: Data("newest".utf8)
                ),
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.utf8PlainText,
                    data: Data("newest".utf8)
                ),
            ])
        ])
        harness.pasteboard.provide(.plainText("stale"))
        var raced = false
        harness.pasteboard.onRead = { [weak pasteboard = harness.pasteboard] in
            guard !raced else { return }
            raced = true
            pasteboard?.snapshot = newest
            pasteboard?.changeCount += 1
        }

        let outcome = await harness.monitor.pollOnce()
        let registerID = try #require(outcome?.registerID)
        #expect(harness.pasteboard.readCount == 2)
        let register = try #require(try harness.store.register(id: registerID))
        #expect(register.text == "newest")
        #expect(register.capturedSnapshot == newest)
    }

    @Test func readFailureAfterChangeRetriesButPersistentFailureSkipsWholeRegister() async throws {
        let harness = try CaptureHarness()
        harness.pasteboard.provide(opaqueSnapshot())
        harness.pasteboard.readError = .unreadableRepresentation("com.example.opaque")
        #expect(await harness.monitor.pollOnce() == .skipped(.unreadable))
        #expect(try harness.store.registers().isEmpty)

        harness.pasteboard.provide(opaqueSnapshot())
        var failedOnce = false
        harness.pasteboard.onRead = { [weak pasteboard = harness.pasteboard] in
            guard let pasteboard else { return }
            if !failedOnce {
                failedOnce = true
                pasteboard.readError = .unreadableRepresentation("com.example.opaque")
                pasteboard.changeCount += 1
            } else {
                pasteboard.readError = nil
            }
        }
        harness.pasteboard.readError = nil
        let retried = await harness.monitor.pollOnce()
        #expect(try #require(retried).isCaptured)
        #expect(try harness.store.registers().count == 1)
    }

    @Test func coalescingRequiresExactItemsRepresentationsBytesAndOrder() async throws {
        let harness = try CaptureHarness()
        let base = CaptureTestSupport.baseTime
        let snapshot = opaqueSnapshot()
        harness.pasteboard.provide(snapshot)
        let first = await harness.monitor.pollOnce()
        let firstID = try #require(first?.registerID)

        harness.clock.nowDate = base.addingTimeInterval(5)
        harness.pasteboard.provide(snapshot)
        #expect(await harness.monitor.pollOnce() == .coalesced(firstID))

        var reordered = snapshot
        reordered.items[0].representations.swapAt(0, 1)
        harness.pasteboard.provide(reordered)
        #expect(try #require(await harness.monitor.pollOnce()).isCaptured)

        var changedByte = snapshot
        changedByte.items[1].representations[0].data = Data([9, 9, 9])
        harness.pasteboard.provide(changedByte)
        #expect(try #require(await harness.monitor.pollOnce()).isCaptured)
        #expect(try harness.store.registers().count == 3)
    }

    @Test func capCountsOpaqueBytesFieldsManagedBytesAndRejectsWithoutPersisting() async throws {
        let snapshot = opaqueSnapshot(64)
        let payload = try JSONEncoder().encode(snapshot)
        #expect(payload.count > snapshot.representationByteCount)
        let register = RegisterSnapshot(
            id: UUID(),
            putboardID: PutboardIdentifiers.clipboardHistory,
            kind: .text,
            text: "kept",
            sourceAppBundleID: "com.apple.Safari",
            sourceAppName: "Safari",
            snapshotPayload: payload,
            localPayload: Data([1, 2, 3]),
            isSyncEligible: true
        )
        let base = payload.count + 3 + 4 + RegisterByteAccounting.persistedFieldBytes(for: register)
        #expect(RegisterByteAccounting.persistedBytes(for: register) == base)
        #expect(
            RegisterByteAccounting.persistedBytes(for: register, additionalManagedBytes: 10)
                == base + 10
        )

        let harness = try CaptureHarness(byteCap: 300)
        let big = opaqueSnapshot(300)
        harness.pasteboard.provide(big)
        #expect(await harness.monitor.pollOnce() == .skipped(.tooLarge))
        #expect(try harness.store.registers().isEmpty)
        #expect(harness.notices.specs.map(\.message) == ["Register is too large to save"])
    }
}
