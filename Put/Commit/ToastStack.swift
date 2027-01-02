import Observation
import SwiftUI

/// A toast's identity stays stable while it moves or its timer is refreshed.
struct PresentedToast: Identifiable {
	let id: UUID
	let spec: ToastSpec
	var isFading = false
}

/// Keeps the newest toast first and owns the independent dismissal timers.
@Observable
final class ToastStack {
	private(set) var toasts: [PresentedToast] = []
	private var tasks: [UUID: Task<Void, Never>] = [:]
	private let capacity = 3

	var onEmpty: (() -> Void)?

	func show(_ spec: ToastSpec) {
		let existing = toasts.first {
			$0.spec.message == spec.message && $0.spec.keycap == spec.keycap
		}
		let toast =
			existing.map { PresentedToast(id: $0.id, spec: spec) }
			?? PresentedToast(id: UUID(), spec: spec)
		tasks.removeValue(forKey: toast.id)?.cancel()

		withAnimation(.smooth(duration: spec.fadeIn)) {
			toasts.removeAll { $0.id == toast.id }
			toasts.insert(toast, at: 0)
			if toasts.count > capacity {
				let removed = toasts.removeLast()
				tasks.removeValue(forKey: removed.id)?.cancel()
			}
		}

		tasks[toast.id] = Task { [weak self] in
			do {
				try await Task.sleep(for: .seconds(spec.fadeIn + spec.hold))
				guard !Task.isCancelled else { return }
				self?.fade(toast.id, duration: spec.fadeOut)
				try await Task.sleep(for: .seconds(spec.fadeOut))
				guard !Task.isCancelled else { return }
				self?.remove(toast.id)
			} catch {
				return
			}
		}
	}

	private func fade(_ id: UUID, duration: Double) {
		guard let index = toasts.firstIndex(where: { $0.id == id }) else {
			return
		}
		withAnimation(.easeIn(duration: duration)) {
			toasts[index].isFading = true
		}
	}

	private func remove(_ id: UUID) {
		tasks.removeValue(forKey: id)
		withAnimation(.smooth(duration: 0.25)) {
			toasts.removeAll { $0.id == id }
		}
		if toasts.isEmpty { onEmpty?() }
	}
}
