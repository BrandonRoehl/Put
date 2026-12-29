import AppKit
import Carbon

/// Why Put was launched, derived from the launch Apple event.
enum LaunchReason: Equatable, Sendable {
    case manual
    case loginItem
}

/// A testable snapshot of the fields Put inspects in the launch Apple event.
struct LaunchEventSignature: Equatable, Sendable {
    let eventClass: AEEventClass?
    let eventID: AEEventID?
    let isLoginItemLaunch: Bool

    init(eventClass: AEEventClass?, eventID: AEEventID?, isLoginItemLaunch: Bool) {
        self.eventClass = eventClass
        self.eventID = eventID
        self.isLoginItemLaunch = isLoginItemLaunch
    }

    init(appleEvent: NSAppleEventDescriptor?) {
        guard let appleEvent else {
            self.init(eventClass: nil, eventID: nil, isLoginItemLaunch: false)
            return
        }
        let loginItemParameter = appleEvent.paramDescriptor(forKeyword: keyAELaunchedAsLogInItem)
        let isLoginItem: Bool
        if let loginItemParameter {
            if loginItemParameter.descriptorType == typeTrue {
                isLoginItem = true
            } else if loginItemParameter.descriptorType == typeFalse {
                isLoginItem = false
            } else {
                isLoginItem = loginItemParameter.booleanValue
            }
        } else {
            isLoginItem = false
        }
        self.init(
            eventClass: appleEvent.eventClass,
            eventID: appleEvent.eventID,
            isLoginItemLaunch: isLoginItem
        )
    }
}

extension LaunchReason {
    init(signature: LaunchEventSignature) {
        if signature.eventClass == kCoreEventClass,
            signature.eventID == kAEOpenApplication,
            signature.isLoginItemLaunch
        {
            self = .loginItem
        } else {
            self = .manual
        }
    }

    static func from(appleEvent: NSAppleEventDescriptor?) -> LaunchReason {
        LaunchReason(signature: LaunchEventSignature(appleEvent: appleEvent))
    }

    static func current() -> LaunchReason {
        from(appleEvent: NSAppleEventManager.shared().currentAppleEvent)
    }
}
