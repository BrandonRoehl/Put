import AppKit
import Foundation

extension OverlayStore {
	/// Relinks exactly one missing reference and reloads the overlay.
	@MainActor
	func relinkMissingReference(
		registerID: UUID,
		referenceIndex: Int,
		to url: URL
	) async throws {
		guard let store, let fileReferences else {
			throw FileReferenceError.storageFailed
		}
		_ = try await fileReferences.relink(
			registerID: registerID,
			referenceIndex: referenceIndex,
			to: url,
			in: store
		)
		reloadRegisters()
	}

	/// Opens the standard file/directory picker for one missing reference.
	@MainActor
	func presentLocatePanel(registerID: UUID, referenceIndex: Int) {
		let panel = NSOpenPanel()
		panel.title = "Locate File"
		panel.prompt = "Locate"
		panel.canChooseFiles = true
		panel.canChooseDirectories = true
		panel.allowsMultipleSelection = false
		panel.canCreateDirectories = false
		panel.begin { [weak self] response in
			Task { @MainActor [weak self] in
				guard response == .OK, let url = panel.url else { return }
				try? await self?.relinkMissingReference(
					registerID: registerID,
					referenceIndex: referenceIndex,
					to: url
				)
			}
		}
	}
}
