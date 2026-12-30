import AppIntents
import Foundation

/// App Intents enum for Register kinds, including the `Any` filter used by
/// Get Latest Register.
nonisolated enum RegisterKindOption: String, CaseIterable, AppEnum {
    case any
    case text
    case richText
    case link
    case image
    case files

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Register Kind")

    static let caseDisplayRepresentations: [RegisterKindOption: DisplayRepresentation] = [
        .any: "Any",
        .text: "Text",
        .richText: "Rich Text",
        .link: "Link",
        .image: "Image",
        .files: "Files",
    ]

    init(kind: RegisterKind) {
        switch kind {
        case .text: self = .text
        case .richText: self = .richText
        case .link: self = .link
        case .image: self = .image
        case .files: self = .files
        }
    }

    /// Nil for `.any`, meaning no kind filter.
    var registerKind: RegisterKind? {
        switch self {
        case .any: nil
        case .text: .text
        case .richText: .richText
        case .link: .link
        case .image: .image
        case .files: .files
        }
    }

    var displayName: String {
        switch self {
        case .any: "Any"
        case .text: "Text"
        case .richText: "Rich Text"
        case .link: "Link"
        case .image: "Image"
        case .files: "Files"
        }
    }

    var symbolName: String {
        switch self {
        case .any: "square.grid.2x2"
        case .text: "text.alignleft"
        case .richText: "doc.richtext"
        case .link: "link"
        case .image: "photo"
        case .files: "doc.on.doc"
        }
    }
}
