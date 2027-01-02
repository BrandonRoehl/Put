import Foundation

@testable import Put

extension RegisterFetchRecorder {
	var summaryObservations: [RegisterFetchObservation] {
		observations.filter {
			if case .summaries = $0.purpose { return true }
			return false
		}
	}
}
