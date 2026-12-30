import Foundation

nonisolated enum RegisterCardPreviewItem: Equatable, Sendable {
    case text(String)
    case richText(Data?, plainText: String)
    case link(String)
    case image(Data?)
    case file(
        name: String,
        isZip: Bool,
        isMissing: Bool = false,
        missingReferenceIndex: Int? = nil
    )
}
