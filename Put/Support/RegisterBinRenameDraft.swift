import Foundation

/// In-progress inline rename draft owned above the fitting and overflowing tab
/// rows so switching layouts preserves the typed name for the same session.
struct RegisterBinRenameDraft: Equatable {
    private(set) var boardID: UUID?
    var name = ""

    mutating func sync(
        editingBoardID: UUID?,
        registerBins: [RegisterBinSnapshot]
    ) {
        guard editingBoardID != boardID else { return }
        boardID = editingBoardID
        name =
            editingBoardID.flatMap { id in
                registerBins.first { $0.id == id }?.name
            } ?? ""
    }
}
