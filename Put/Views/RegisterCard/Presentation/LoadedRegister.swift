import Foundation

/// A full Register snapshot paired with its derived card presentation.
nonisolated struct LoadedRegister: Sendable {
	var snapshot: RegisterSnapshot
	var presentation: RegisterCardPresentation
}
