import CoreTransferable
import Foundation
import Testing
import UniformTypeIdentifiers

@testable import Put

extension RegisterDragPayloadTests {
	@Test func overlaySelectionKeepsExternalContentSingleRegisterOnly()
		async throws
	{
		let alpha = try ImageExportFixtures.register(
			kind: .text,
			snapshot: .plainText("Alpha"),
			text: "Alpha"
		)
		let beta = try ImageExportFixtures.register(
			kind: .text,
			snapshot: .plainText("Beta"),
			text: "Beta"
		)
		let gamma = try ImageExportFixtures.register(
			kind: .text,
			snapshot: .plainText("Gamma"),
			text: "Gamma"
		)
		let registers = [alpha, beta, gamma]
		let loader = FakeRegisterLoader(
			active: registers.map { RegisterSummary(id: $0.id) },
			loaded: Dictionary(
				uniqueKeysWithValues: registers.map { register in
					(
						register.id,
						RegisterCardPresentationBuilder.make(
							register: register,
							missingReferences: []
						)
					)
				}
			)
		)
		let overlay = OverlayStore(loader: loader)
		await overlay.presentForTesting()
		let alphaSnapshot = try #require(
			overlay.loadedRegister(for: alpha.id)?.snapshot
		)
		let betaSnapshot = try #require(
			overlay.loadedRegister(for: beta.id)?.snapshot
		)

		let singleSelected = overlay.dragPayload(for: alphaSnapshot)
		#expect(singleSelected.internalPayload == .registers([alpha.id]))
		#expect(singleSelected.isSingleRegister)
		#expect(singleSelected.externalTextData == Data("Alpha".utf8))

		let unselected = overlay.dragPayload(for: betaSnapshot)
		#expect(unselected.internalPayload == .register(beta.id))
		#expect(unselected.isSingleRegister)
		#expect(unselected.externalTextData == Data("Beta".utf8))

		overlay.toggleSelection(registerID: gamma.id)
		let multiSelected = overlay.dragPayload(for: alphaSnapshot)
		#expect(
			multiSelected.internalPayload
				== .registers([alpha.id, gamma.id])
		)
		#expect(!multiSelected.isSingleRegister)
		#expect(multiSelected.externalTextData == nil)
		let provider = NSItemProvider()
		provider.register(multiSelected)
		#expect(
			provider.registeredTypeIdentifiers.contains(
				UTType.putDragPayload.identifier
			)
		)
		#expect(
			!provider.registeredTypeIdentifiers.contains(
				UTType.utf8PlainText.identifier
			)
		)

		let stillUnselected = overlay.dragPayload(for: betaSnapshot)
		#expect(stillUnselected.internalPayload == .register(beta.id))
		#expect(stillUnselected.externalTextData == Data("Beta".utf8))
	}
}
