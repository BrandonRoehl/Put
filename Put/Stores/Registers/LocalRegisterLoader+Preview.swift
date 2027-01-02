import Foundation

extension LocalRegisterLoader {
	/// Small in-memory fixtures for SwiftUI previews.
	static func preview() -> LocalRegisterLoader {
		let now = Date()
		let history = RegisterBinIdentifiers.clipboardHistory
		let registers = [
			RegisterSnapshot(
				id: UUID(),
				registerBinID: history,
				kind: .text,
				text: "Copied from Notes",
				sourceAppName: "Notes",
				isSyncEligible: true,
				captureTime: now,
				entryTime: now,
				updatedAt: now
			),
			RegisterSnapshot(
				id: UUID(),
				registerBinID: history,
				kind: .text,
				text: "https://put.app",
				sourceAppName: "Safari",
				isSyncEligible: true,
				captureTime: now.addingTimeInterval(-60),
				entryTime: now.addingTimeInterval(-60),
				updatedAt: now.addingTimeInterval(-60)
			),
			RegisterSnapshot(
				id: UUID(),
				registerBinID: history,
				kind: .text,
				text: "A small preview fixture",
				sourceAppName: "Terminal",
				isSyncEligible: true,
				captureTime: now.addingTimeInterval(-120),
				entryTime: now.addingTimeInterval(-120),
				updatedAt: now.addingTimeInterval(-120)
			),
		]
		return LocalRegisterLoader(registers: registers)
	}
}
