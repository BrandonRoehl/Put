#if PUT_SPARKLE_SUPPORTED
	import Foundation

	/// Supported scheduled check intervals.
	enum UpdateCheckFrequency: TimeInterval, CaseIterable, Equatable, Sendable {
		case hourly = 3600
		case daily = 86400
		case weekly = 604800
		case monthly = 2_592_000

		var seconds: TimeInterval { rawValue }

		var title: String {
			switch self {
			case .hourly: "Hourly"
			case .daily: "Daily"
			case .weekly: "Weekly"
			case .monthly: "Monthly"
			}
		}
	}
#endif
