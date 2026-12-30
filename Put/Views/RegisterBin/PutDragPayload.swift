import CoreTransferable
import Foundation
import UniformTypeIdentifiers

extension UTType {
    nonisolated static let putDragPayload = UTType(
        exportedAs: "com.brandonroehl.Put.dragPayload"
    )
}

/// Local drag payload for moving Registers and reordering custom RegisterBin tabs.
nonisolated struct PutDragPayload: Codable, Transferable, Equatable {
    enum Kind: Codable, Equatable {
        case register(UUID)
        case registers([UUID])
        case registerBinTab(UUID)
    }

    var kind: Kind

    static func register(_ id: UUID) -> PutDragPayload {
        PutDragPayload(kind: .register(id))
    }

    static func registers(_ ids: [UUID]) -> PutDragPayload {
        PutDragPayload(kind: .registers(ids))
    }

    static func registerBinTab(_ id: UUID) -> PutDragPayload {
        PutDragPayload(kind: .registerBinTab(id))
    }

    /// Dragging a selected card carries all selected IDs in visible order;
    /// dragging an unselected card carries only that card.
    static func registerDrag(
        registerID: UUID,
        selectedRegisterIDs: [UUID]
    ) -> PutDragPayload {
        guard selectedRegisterIDs.contains(registerID) else {
            return .register(registerID)
        }
        return .registers(selectedRegisterIDs)
    }

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .putDragPayload)
    }
}
