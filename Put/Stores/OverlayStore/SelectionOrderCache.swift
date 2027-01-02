import Foundation

/// Cached visible-order projection of Selected Registers.
///
/// The store owns this value and invalidates the cached IDs whenever selection,
/// visibility, or access changes.
struct SelectionOrderCache {
	var cachedIDs: [UUID]?
	var orderingPassCount = 0
}
