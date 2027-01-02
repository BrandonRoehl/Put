import SwiftUI

extension RegisterBinTabView {
	var nameField: some View {
		TextField("", text: $renameDraft.name)
			.textFieldStyle(.plain)
			.font(
				.system(
					size: RegisterBinTabLayout.baseFontSize,
					weight: .medium
				)
			)
			.foregroundStyle(.primary)
			.frame(width: RegisterBinTabLayout.nameFieldWidth)
			.focused($isNameFocused)
			.accessibilityLabel("Bin name")
			.onSubmit {
				commitName()
			}
			.onAppear {
				startEditing()
			}
			.onChange(of: isEditing) { _, editing in
				if editing { startEditing() }
			}
	}

	private func startEditing() {
		renameDraft.sync(
			editingBoardID: board.id,
			registerBins: store.registerBins
		)
		Task {
			isNameFocused = true
		}
	}

	private func commitName() {
		guard isEditing, store.editingRegisterBinID == board.id else { return }
		store.commitRename(of: board.id, to: renameDraft.name)
	}
}
