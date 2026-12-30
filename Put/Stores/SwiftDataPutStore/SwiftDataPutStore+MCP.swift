import Foundation
import SwiftData

extension SwiftDataPutStore {
    func registerCount(onPutboard boardID: UUID) throws -> Int {
        let descriptor = FetchDescriptor<Register>(
            predicate: #Predicate { register in register.putboardID == boardID }
        )
        return try context.fetchCount(descriptor)
    }

    /// Storage-driven search over the persisted derived `searchableText`
    /// projection across the selected Putboard scope in one query. Only the
    /// properties needed for MCP summaries materialize; payloads and searchable
    /// text are never fetched.
    func registerMatches(
        inPutboardIDs boardIDs: Set<UUID>,
        matching query: String?,
        kind: RegisterKind?
    ) throws -> [RegisterSnapshot] {
        guard !boardIDs.isEmpty else { return [] }
        let optionalPutboardIDs: [UUID?] = boardIDs.map(Optional.some)
        let trimmedQuery = query?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let predicate = makeSearchPredicate(
            optionalPutboardIDs: optionalPutboardIDs,
            query: trimmedQuery,
            kind: kind
        )
        var descriptor = FetchDescriptor<Register>(predicate: predicate)
        descriptor.propertiesToFetch = [
            \.id, \.putboardID, \.kindRawValue, \.text, \.sourceAppBundleID,
            \.sourceAppName, \.captureTime, \.entryTime,
        ]
        let models = try fetchRegisters(descriptor)
        let snapshots = models.map { model in
            RegisterSnapshot(
                id: model.id,
                putboardID: model.putboardID,
                kind: RegisterKind(rawValue: model.kindRawValue) ?? .text,
                text: model.text,
                sourceAppBundleID: model.sourceAppBundleID,
                sourceAppName: model.sourceAppName,
                isSyncEligible: false,
                captureTime: model.captureTime,
                entryTime: model.entryTime,
                updatedAt: nil
            )
        }
        return snapshots.sorted { StorageSnapshotSorting.registers($0, $1) }
    }

    /// Storage-driven cross-Putboard search over the persisted derived
    /// `searchableText` projection, ordered and limited after filtering.
    func registerSearchSnapshots(
        inPutboardIDs boardIDs: Set<UUID>,
        matching query: String,
        kind: RegisterKind?,
        limit: Int
    ) throws -> [RegisterSnapshot] {
        guard limit > 0, !boardIDs.isEmpty else { return [] }
        let matches = try registerMatches(
            inPutboardIDs: boardIDs,
            matching: query,
            kind: kind
        )
        return Array(matches.prefix(limit))
    }

    private func makeSearchPredicate(
        optionalPutboardIDs: [UUID?],
        query: String,
        kind: RegisterKind?
    ) -> Predicate<Register> {
        if let kind {
            let rawKind = kind.rawValue
            if query.isEmpty {
                return #Predicate<Register> { register in
                    optionalPutboardIDs.contains(register.putboardID)
                        && register.kindRawValue == rawKind
                }
            }
            return #Predicate<Register> { register in
                optionalPutboardIDs.contains(register.putboardID)
                    && register.kindRawValue == rawKind
                    && register.searchableText?.localizedStandardContains(query) == true
            }
        }
        if query.isEmpty {
            return #Predicate<Register> { register in
                optionalPutboardIDs.contains(register.putboardID)
            }
        }
        return #Predicate<Register> { register in
            optionalPutboardIDs.contains(register.putboardID)
                && register.searchableText?.localizedStandardContains(query) == true
        }
    }
}
