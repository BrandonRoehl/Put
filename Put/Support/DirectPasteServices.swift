import AppKit

/// Accessibility permission seam. Fakes are injected in tests; real calls compile only in Direct.
@MainActor
protocol AccessibilityTrustProviding: AnyObject {
    func isTrusted() -> Bool
    @discardableResult
    func requestPrompt() -> Bool
}

/// Asks the previous application to become active again.
@MainActor
protocol PreviousAppActivating: AnyObject {
    @discardableResult
    func activate() -> Bool
}

/// Reports whether the previous application has actually become frontmost.
@MainActor
protocol FrontmostAppChecking: AnyObject {
    func isFrontmost() -> Bool
}

/// Synthesizes the Command-V paste keystroke.
@MainActor
protocol PasteKeystrokePosting: AnyObject {
    @discardableResult
    func postCommandV() -> Bool
}

/// Paired activation and frontmost checks for one previous application target.
@MainActor
struct PreviousAppTarget {
    let activator: any PreviousAppActivating
    let frontmost: any FrontmostAppChecking

    init(_ target: any PreviousAppActivating & FrontmostAppChecking) {
        self.activator = target
        self.frontmost = target
    }

    init(
        activator: any PreviousAppActivating,
        frontmost: any FrontmostAppChecking
    ) {
        self.activator = activator
        self.frontmost = frontmost
    }
}

/// Real previous-app target backed by `NSRunningApplication`.
@MainActor
final class RunningApplicationPreviousApp: PreviousAppActivating, FrontmostAppChecking {
    private let application: NSRunningApplication

    init(_ application: NSRunningApplication) {
        self.application = application
    }

    @discardableResult
    func activate() -> Bool {
        application.activate(options: [])
    }

    func isFrontmost() -> Bool {
        NSWorkspace.shared.frontmostApplication?.processIdentifier == application.processIdentifier
    }
}

#if PUT_DIRECT_PASTE_SUPPORTED
    @MainActor
    final class SystemAccessibilityTrustProvider: AccessibilityTrustProviding {
        func isTrusted() -> Bool {
            DirectPasteAccess.isAccessibilityTrusted
        }

        @discardableResult
        func requestPrompt() -> Bool {
            DirectPasteAccess.requestAccessibilityPrompt()
        }
    }

    @MainActor
    final class SystemPasteKeystrokePoster: PasteKeystrokePosting {
        @discardableResult
        func postCommandV() -> Bool {
            DirectPasteAccess.postCommandV()
        }
    }
#else
    @MainActor
    final class SystemAccessibilityTrustProvider: AccessibilityTrustProviding {
        func isTrusted() -> Bool {
            false
        }

        @discardableResult
        func requestPrompt() -> Bool {
            false
        }
    }

    @MainActor
    final class SystemPasteKeystrokePoster: PasteKeystrokePosting {
        @discardableResult
        func postCommandV() -> Bool {
            false
        }
    }
#endif

/// Polls frontmost state with an injectable clock until the activation deadline.
@MainActor
struct DirectPasteActivationWaiter {
    static let timeoutSeconds: TimeInterval = 2.0
    static let pollInterval: Duration = .milliseconds(50)
    static let maxPolls = 40

    let clock: any ClipboardClock

    func wait(for checker: any FrontmostAppChecking) async -> Bool {
        if checker.isFrontmost() { return true }
        let deadline = clock.now().addingTimeInterval(Self.timeoutSeconds)
        var polls = 0
        while clock.now() < deadline, polls < Self.maxPolls {
            do {
                try await clock.sleep(for: Self.pollInterval)
            } catch {
                return false
            }
            if Task.isCancelled { return false }
            if checker.isFrontmost() { return true }
            polls += 1
        }
        return checker.isFrontmost()
    }
}

/// Test/fallback providers that never touch system APIs.
@MainActor
final class DisabledAccessibilityTrustProvider: AccessibilityTrustProviding {
    func isTrusted() -> Bool {
        false
    }

    @discardableResult
    func requestPrompt() -> Bool {
        false
    }
}

@MainActor
final class DisabledPasteKeystrokePoster: PasteKeystrokePosting {
    @discardableResult
    func postCommandV() -> Bool {
        false
    }
}
