import Foundation

nonisolated enum RegisterDragExportError: Error, Equatable, Sendable {
	case exportFailed
	case noExportedImageFile
	case fileMissing
	case textUnavailable
}
