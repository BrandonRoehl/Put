import Foundation
import Testing

@testable import Put

@MainActor
final class UpdateTestSignal {
    private var signaled = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func signal() {
        signaled = true
        let current = waiters
        waiters = []
        for waiter in current {
            waiter.resume()
        }
    }

    func wait() async {
        if signaled { return }
        await withCheckedContinuation { continuation in
            if signaled {
                continuation.resume()
            } else {
                waiters.append(continuation)
            }
        }
    }

    func reset() {
        signaled = false
    }
}

@MainActor
final class FakeUpdateNotificationService: UpdateNotificationServicing {
    var authorization: UpdateNotificationAuthorization = .authorized
    var requestAuthorizationResult: UpdateNotificationAuthorization = .authorized
    var addError: Error?
    var suspendAdds = false
    var suspendAuthorizationStatus = false
    var suspendAuthorizationRequest = false

    var installDelegateCount = 0
    var authorizationStatusCallCount = 0
    var pendingLookupCount = 0
    var deliveredLookupCount = 0
    var requestAuthorizationCount = 0
    var openSettingsCount = 0
    var addCalls: [UpdateNotificationRequest] = []
    var removedPending: [String] = []
    var removedDelivered: [String] = []
    var pending: [String: UpdateNotificationRequest] = [:]
    var delivered: [String: UpdateNotificationRequest] = [:]
    var onClick: (@MainActor (String) -> Void)?

    let addStarted = UpdateTestSignal()
    let statusStarted = UpdateTestSignal()
    let requestStarted = UpdateTestSignal()
    private var addWaiters: [CheckedContinuation<Void, Error>] = []
    private var statusWaiters: [CheckedContinuation<Void, Never>] = []
    private var requestWaiters: [CheckedContinuation<Void, Never>] = []

    func installDelegate(onClick: @escaping @MainActor (String) -> Void) {
        installDelegateCount += 1
        self.onClick = onClick
    }

    func authorizationStatus() async -> UpdateNotificationAuthorization {
        authorizationStatusCallCount += 1
        statusStarted.signal()
        if suspendAuthorizationStatus {
            await withCheckedContinuation { continuation in
                statusWaiters.append(continuation)
            }
        }
        return authorization
    }

    func requestAuthorization() async -> UpdateNotificationAuthorization {
        requestAuthorizationCount += 1
        requestStarted.signal()
        if suspendAuthorizationRequest {
            await withCheckedContinuation { continuation in
                requestWaiters.append(continuation)
            }
        }
        authorization = requestAuthorizationResult
        return authorization
    }

    func add(_ request: UpdateNotificationRequest) async throws {
        addCalls.append(request)
        addStarted.signal()
        if suspendAdds {
            try await withCheckedThrowingContinuation { continuation in
                addWaiters.append(continuation)
            }
        }
        if let addError {
            throw addError
        }
        pending[request.identifier] = request
    }

    func removePending(identifiers: [String]) async {
        removedPending.append(contentsOf: identifiers)
        for identifier in identifiers {
            pending.removeValue(forKey: identifier)
        }
    }

    func removeDelivered(identifiers: [String]) async {
        removedDelivered.append(contentsOf: identifiers)
        for identifier in identifiers {
            delivered.removeValue(forKey: identifier)
        }
    }

    func pendingIdentifiers() async -> [String] {
        pendingLookupCount += 1
        return Array(pending.keys)
    }

    func deliveredIdentifiers() async -> [String] {
        deliveredLookupCount += 1
        return Array(delivered.keys)
    }

    func openNotificationSettings() {
        openSettingsCount += 1
    }

    func releaseAdd(error: Error? = nil) {
        guard !addWaiters.isEmpty else { return }
        let waiter = addWaiters.removeFirst()
        if let error {
            waiter.resume(throwing: error)
        } else {
            waiter.resume()
        }
    }

    func releaseAuthorizationStatus() {
        let waiters = statusWaiters
        statusWaiters = []
        for waiter in waiters {
            waiter.resume()
        }
    }

    func releaseAuthorizationRequest() {
        let waiters = requestWaiters
        requestWaiters = []
        for waiter in waiters {
            waiter.resume()
        }
    }

    func deliverPending() {
        for (identifier, request) in pending {
            delivered[identifier] = request
        }
        pending = [:]
    }

    func simulateClick(identifier: String) {
        onClick?(identifier)
    }
}
