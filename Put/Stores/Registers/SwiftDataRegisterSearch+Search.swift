import Foundation
import SwiftData

extension SwiftDataRegisterSearch {
	func sourceApps(
		onRegisterBins registerBinIDs: [UUID]
	) async throws -> [SearchSourceAppOption] {
		try Task.checkCancellation()
		let boards = deduplicatedRegisterBinIDs(registerBinIDs)
		guard !boards.isEmpty else { return [] }
		let optionalRegisterBinIDs: [UUID?] = boards.map(Optional.some)
		let predicate = #Predicate<Register> { register in
			optionalRegisterBinIDs.contains(register.registerBinID)
		}
		let context = ModelContext(container)
		var descriptor = FetchDescriptor<Register>(predicate: predicate)
		descriptor.propertiesToFetch = [\.sourceAppBundleID, \.sourceAppName]
		let models = try context.fetch(descriptor)
		fetchObserver?(
			RegisterFetchObservation(
				purpose: .sourceApps,
				properties: ["sourceAppBundleID", "sourceAppName"],
				fetchLimit: descriptor.fetchLimit,
				resultCount: models.count
			)
		)
		try Task.checkCancellation()
		var namesByID: [SourceAppFilterID: String] = [:]
		for (index, model) in models.enumerated() {
			if index % 64 == 0 {
				try Task.checkCancellation()
			}
			SearchSourceAppOption.merge(
				bundleID: model.sourceAppBundleID,
				sourceAppName: model.sourceAppName,
				into: &namesByID
			)
		}
		try Task.checkCancellation()
		return SearchSourceAppOption.sorted(namesByID)
	}

	/// External consumers need preview fields, never full pasteboard payloads.
	func matches(_ request: RegisterSearchRequest) async throws
		-> [RegisterSnapshot]
	{
		guard !request.boardIDs.isEmpty, request.limit > 0 else { return [] }
		let query = request.query
		try await prepare(query)
		let predicate = summaryPredicate(
			onRegisterBins: Array(request.boardIDs),
			matching: query.isEmpty ? nil : query,
			kind: request.kind
		)
		let context = ModelContext(container)
		var descriptor = FetchDescriptor<Register>(predicate: predicate)
		descriptor.propertiesToFetch = [
			\.id, \.registerBinID, \.kindRawValue, \.text, \.sourceAppBundleID,
			\.sourceAppName, \.captureTime, \.entryTime,
		]
		let models = try context.fetch(descriptor)
		try Task.checkCancellation()
		var matches: [RegisterSnapshot] = []
		for model in models {
			try Task.checkCancellation()
			matches.append(
				RegisterSnapshot(
					id: model.id,
					registerBinID: model.registerBinID,
					kind: RegisterKind(rawValue: model.kindRawValue) ?? .text,
					text: model.text,
					sourceAppBundleID: model.sourceAppBundleID,
					sourceAppName: model.sourceAppName,
					isSyncEligible: false,
					captureTime: model.captureTime,
					entryTime: model.entryTime,
					updatedAt: nil
				)
			)
		}
		matches.sort(by: request.precedes)
		try Task.checkCancellation()
		return Array(matches.prefix(request.limit))
	}
}
