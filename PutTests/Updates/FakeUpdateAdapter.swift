import Foundation
import Testing

@testable import Put

@MainActor
final class FakeUpdateAdapter: UpdateAdapting {
    var canCheckForUpdates: Bool
    var sessionInProgress: Bool
    var lastUpdateCheckDate: Date?
    var onStateChange: (() -> Void)?
    var onEvent: ((UpdateAdapterEvent) -> Void)?
    var startCount = 0
    var checkCount = 0
    var tearDownCount = 0
    var onCheck: (() -> Void)?

    init(
        canCheckForUpdates: Bool = true,
        sessionInProgress: Bool = false,
        lastUpdateCheckDate: Date? = nil
    ) {
        self.canCheckForUpdates = canCheckForUpdates
        self.sessionInProgress = sessionInProgress
        self.lastUpdateCheckDate = lastUpdateCheckDate
    }

    func start() {
        startCount += 1
    }

    func checkForUpdates() {
        checkCount += 1
        onCheck?()
    }

    func tearDown() {
        tearDownCount += 1
    }

    func setCanCheck(_ canCheck: Bool) {
        canCheckForUpdates = canCheck
        onStateChange?()
    }

    func setState(
        canCheck: Bool? = nil,
        sessionInProgress: Bool? = nil,
        lastUpdateCheckDate: Date? = nil
    ) {
        if let canCheck { canCheckForUpdates = canCheck }
        if let sessionInProgress { self.sessionInProgress = sessionInProgress }
        if let lastUpdateCheckDate { self.lastUpdateCheckDate = lastUpdateCheckDate }
        onStateChange?()
    }

    func emit(_ event: UpdateAdapterEvent) {
        onEvent?(event)
    }
}
