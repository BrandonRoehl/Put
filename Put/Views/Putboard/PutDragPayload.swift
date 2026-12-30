import CoreTransferable
import Foundation
import UniformTypeIdentifiers

extension UTType {
    nonisolated static let putDragPayload = UTType(
        exportedAs: "com.brandonroehl.Put.dragPayload"
    )
}

/// Local drag payload for moving Registers and reordering custom Putboard tabs.
nonisolated struct PutDragPayload: Codable, Transferable {
    enum Kind: Codable {
        case register(UUID)
        case registers([UUID])
        case putboardTab(UUID)
    }

    var kind: Kind

    static func register(_ id: UUID) -> PutDragPayload {
        PutDragPayload(kind: .register(id))
    }

    static func registers(_ ids: [UUID]) -> PutDragPayload {
        PutDragPayload(kind: .registers(ids))
    }

    static func putboardTab(_ id: UUID) -> PutDragPayload {
        PutDragPayload(kind: .putboardTab(id))
    }

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .putDragPayload)
    }
}
