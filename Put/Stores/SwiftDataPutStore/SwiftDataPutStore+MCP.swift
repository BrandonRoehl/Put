import Foundation
import SwiftData

extension SwiftDataPutStore {
    func registerCount(onPutboard boardID: UUID) throws -> Int {
        let descriptor = FetchDescriptor<Register>(
            predicate: #Predicate { register in register.putboardID == boardID }
        )
        return try context.fetchCount(descriptor)
    }

    func registerMatches(_ request: RegisterSearchRequest) async throws -> [RegisterSnapshot] {
        try await search.matches(request)
    }
}
