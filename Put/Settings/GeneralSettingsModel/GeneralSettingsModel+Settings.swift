import Foundation

extension GeneralSettingsModel {
    func setLaunchAtLoginEnabled(_ enabled: Bool) {
        do {
            try launchAtLoginService.setEnabled(enabled)
        } catch {
            // Reflect the actual system state instead of throwing from the UI toggle.
        }
        launchAtLoginEnabled = launchAtLoginService.isEnabled
        try? store.setLaunchAtLogin(launchAtLoginEnabled)
    }

    /// Re-reads Direct Paste status without requesting Accessibility permission.
    func refreshDirectPasteStatus() {
        guard let directPasteCoordinator else { return }
        directPaste = directPasteCoordinator.settings()
    }

    func setDirectPasteEnabled(_ enabled: Bool) {
        directPasteCoordinator?.trySetEnabled(enabled)
        refreshDirectPasteStatus()
    }

    func openAccessibilitySystemSettings() {
        directPasteCoordinator?.openSystemSettings()
    }

    func setAlwaysPastePlainText(_ enabled: Bool) {
        alwaysPastePlainText = enabled
        try? store.setAlwaysPastePlainText(enabled)
        onAlwaysPastePlainTextChange(enabled)
    }

    func setFileStorageMode(_ mode: FileStorageMode) {
        fileStorageMode = mode
        try? store.setFileStorageMode(mode)
    }

    func setPasteImagesAsFiles(_ enabled: Bool) {
        pasteImagesAsFiles = enabled
        try? store.setPasteImagesAsFiles(enabled)
    }

    func setSoundEffectsEnabled(_ enabled: Bool) {
        soundEffectsEnabled = enabled
        try? store.setSoundEffectsEnabled(enabled)
    }

    func setShowMenuBarIcon(_ visible: Bool) {
        showMenuBarIcon = visible
        try? store.setShowMenuBarIcon(visible)
        onMenuBarVisibilityChange(visible)
    }

    func setShowPutDuringScreenSharing(_ visible: Bool) {
        showPutDuringScreenSharing = visible
        try? store.setShowPutDuringScreenSharing(visible)
        onScreenSharingVisibilityChange(visible)
    }

    func setHistoryCapacityIndex(_ index: Int) {
        let clamped = min(max(index, 0), HistoryCapacity.allowedCounts.count - 1)
        setHistoryCapacity(HistoryCapacity.allowedCounts[clamped])
    }

    func setHistoryCapacity(_ count: Int) {
        guard HistoryCapacity.allowedCounts.contains(count) else { return }
        do {
            try store.setHistoryCapacity(count)
            historyCapacity = count
            onDataChange()
        } catch {
            // Capacity is best-effort; keep showing the canonical stored value after a failed save.
            historyCapacity = (try? store.historyCapacity()) ?? historyCapacity
        }
    }

    @discardableResult
    func clearClipboardHistory() -> Int {
        let removed = (try? store.clearClipboardHistory()) ?? 0
        onDataChange()
        return removed
    }

    func openPasteboardSystemSettings() {
        accessController?.openSystemSettings()
    }
}

private extension DirectPasteCoordinator {
    func trySetEnabled(_ enabled: Bool) {
        do {
            try setEnabled(enabled)
        } catch {
            // Persisting the toggle failure leaves the coordinator's status unchanged.
        }
    }
}
