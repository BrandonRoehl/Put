import Foundation

/// In-progress inline rename draft owned above the fitting and overflowing tab
/// rows so switching layouts preserves the typed name for the same session.
struct PutboardRenameDraft: Equatable {
    private(set) var boardID: UUID?
    var name = ""

    mutating func sync(
        editingBoardID: UUID?,
        putboards: [PutboardSnapshot]
    ) {
        guard editingBoardID != boardID else { return }
        boardID = editingBoardID
        name =
            editingBoardID.flatMap { id in
                putboards.first { $0.id == id }?.name
            } ?? ""
    }
}
