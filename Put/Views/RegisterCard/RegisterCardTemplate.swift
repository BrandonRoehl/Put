import Foundation

nonisolated enum RegisterCardTemplate: Equatable, Sendable {
    case plainText
    case richText
    case link
    case image
    case files
    case mixed
}
