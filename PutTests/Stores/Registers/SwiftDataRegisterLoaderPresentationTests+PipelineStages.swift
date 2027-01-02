import AppKit
import CoreGraphics
import Foundation
import SwiftData
import Testing

@testable import Put

extension SwiftDataRegisterLoaderPresentationTests {
	@Test
	func fetchModelConversionAndFileChecksCompleteBeforePresentationTasksStart()
		async throws
	{
		let store = try makeStore()
		let saved = try (0..<6).map { index in
			try saveText("Phase \(index)", time: Double(index), in: store)
		}
		let ids = saved.map(\.id)
		let log = PresentationEventLog()
		let checker = PresentationFileCheckWitness(eventLog: log)
		let witness = PresentationBuildWitness(
			eventLog: log,
			fixedNow: fixedNow
		)
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			fileReferences: checker,
			fetchObserver: { observation in
				if observation.purpose == .loadRegisters {
					log.record("fetch:\(observation.resultCount)")
				}
			},
			makePresentation: witness.build
		)

		let loaded = try await loader.loadRegisters(ids: ids)

		let events = log.events
		#expect(loaded.count == ids.count)
		#expect(events.count == 1 + ids.count + ids.count)
		#expect(events.first == "fetch:\(ids.count)")
		let fileEvents = Array(events.dropFirst().prefix(ids.count))
		let buildEvents = Array(events.suffix(ids.count))
		#expect(fileEvents.allSatisfy { $0.hasPrefix("file:") })
		#expect(buildEvents.allSatisfy { $0.hasPrefix("build:") })
		#expect(Set(fileEvents) == Set(ids.map { "file:\($0.uuidString)" }))
		#expect(Set(buildEvents) == Set(ids.map { "build:\($0.uuidString)" }))
	}

	@Test func cancellationOnLastFileCheckPreventsAllPresentationBuilds()
		async throws
	{
		let store = try makeStore()
		let saved = try (0..<5).map { index in
			try saveText("Last Check \(index)", time: Double(index), in: store)
		}
		let checker = PresentationFileCheckWitness(cancelOnCall: saved.count)
		let witness = PresentationBuildWitness(fixedNow: fixedNow)
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			fileReferences: checker,
			makePresentation: witness.build
		)

		await #expect(throws: CancellationError.self) {
			_ = try await Task {
				try await loader.loadRegisters(ids: saved.map(\.id))
			}.value
		}
		#expect(checker.callCount == saved.count)
		#expect(witness.startedCount == 0)
		#expect(witness.finishedCount == 0)
	}
}
