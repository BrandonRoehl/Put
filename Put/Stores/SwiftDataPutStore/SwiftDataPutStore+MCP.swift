import Foundation
import SwiftData

extension SwiftDataPutStore {
    func registerCount(onPutboard boardID: UUID) throws -> Int {
        let descriptor = FetchDescriptor<Register>(
            predicate: #Predicate { register in register.putboardID == boardID }
        )
        return try context.fetchCount(descriptor)
    }

    /// Storage-driven cross-Putboard search over the persisted derived
    /// `searchableText` projection. Each accessible Putboard contributes at
    /// most `limit` lightweight rows, then the merged rows are ordered and
    /// limited. Local payloads and full searchable text never materialize.
    func registerSearchSnapshots(
        inPutboardIDs boardIDs: Set<UUID>,
        matching query: String,
        kind: RegisterKind?,
        limit: Int
    ) throws -> [RegisterSnapshot] {
        guard limit > 0, !boardIDs.isEmpty else { return [] }
        var snapshots: [RegisterSnapshot] = []
        snapshots.reserveCapacity(min(limit * boardIDs.count, 512))
        for boardID in boardIDs {
            var descriptor = FetchDescriptor<Register>(
                predicate: makeSearchPredicate(
                    boardID: boardID,
                    query: query,
                    kind: kind
                ),
                sortBy: [
                    SortDescriptor(\.entryTime, order: .reverse),
                    SortDescriptor(\.id, order: .forward),
                ]
            )
            descriptor.fetchLimit = limit
            descriptor.propertiesToFetch = [
                \.id, \.putboardID, \.kindRawValue, \.text, \.sourceAppBundleID,
                \.sourceAppName, \.localMetadataPayload, \.captureTime, \.entryTime,
            ]
            let models = try fetchRegisters(descriptor)
            for model in models {
                snapshots.append(
                    RegisterSnapshot(
                        id: model.id,
                        putboardID: model.putboardID,
                        kind: RegisterKind(rawValue: model.kindRawValue) ?? .text,
                        text: model.text,
                        sourceAppBundleID: model.sourceAppBundleID,
                        sourceAppName: model.sourceAppName,
                        localMetadataPayload: model.localMetadataPayload,
                        isSyncEligible: false,
                        captureTime: model.captureTime,
                        entryTime: model.entryTime,
                        updatedAt: nil
                    )
                )
            }
        }
        snapshots.sort { StorageSnapshotSorting.registers($0, $1) }
        return Array(snapshots.prefix(limit))
    }

    private func makeSearchPredicate(
        boardID: UUID,
        query: String,
        kind: RegisterKind?
    ) -> Predicate<Register> {
        if let kind {
            let rawKind = kind.rawValue
            if query.isEmpty {
                return #Predicate<Register> { register in
                    register.putboardID == boardID && register.kindRawValue == rawKind
                }
            }
            return #Predicate<Register> { register in
                register.putboardID == boardID
                    && register.kindRawValue == rawKind
                    && register.searchableText?.localizedStandardContains(query) == true
            }
        }
        if query.isEmpty {
            return #Predicate<Register> { register in register.putboardID == boardID }
        }
        return #Predicate<Register> { register in
            register.putboardID == boardID
                && register.searchableText?.localizedStandardContains(query) == true
        }
    }
}
