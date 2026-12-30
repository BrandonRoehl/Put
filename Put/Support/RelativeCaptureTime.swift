import Foundation

/// Relative capture-time text shown on Register cards.
nonisolated enum RelativeCaptureTime {
    static func text(for date: Date?, relativeTo now: Date) -> String {
        guard let date else { return "" }
        let interval = now.timeIntervalSince(date)
        if interval < 60 {
            return "Just now"
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: now)
    }
}
