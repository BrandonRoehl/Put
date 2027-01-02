import Foundation

enum ProjectionSyncError: Error, Equatable {
	case duplicateRegisterBinIdentity(UUID)
	case duplicateRegisterIdentity(UUID)
}
