import Foundation

nonisolated enum RegisterCardTemplate: Equatable, Sendable {
    case ruledPaper
    case richText
    case link
    case image
    case files
    case mixed
}
