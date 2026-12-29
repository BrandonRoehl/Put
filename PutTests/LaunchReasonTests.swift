import AppKit
import Carbon
import Testing

@testable import Put

struct LaunchReasonTests {
    @Test func openApplicationWithLoginItemParameterIsLoginItem() {
        let signature = LaunchEventSignature(
            eventClass: kCoreEventClass,
            eventID: kAEOpenApplication,
            isLoginItemLaunch: true
        )
        #expect(LaunchReason(signature: signature) == .loginItem)
    }

    @Test func openApplicationWithoutLoginItemParameterIsManual() {
        let signature = LaunchEventSignature(
            eventClass: kCoreEventClass,
            eventID: kAEOpenApplication,
            isLoginItemLaunch: false
        )
        #expect(LaunchReason(signature: signature) == .manual)
    }

    @Test func missingEventIsManual() {
        #expect(LaunchReason.from(appleEvent: nil) == .manual)
    }

    @Test func otherEventClassIsManual() {
        let signature = LaunchEventSignature(
            eventClass: AEEventClass(kAEReopenApplication),
            eventID: kAEOpenApplication,
            isLoginItemLaunch: true
        )
        #expect(LaunchReason(signature: signature) == .manual)
    }

    @Test func otherEventIDIsManual() {
        let signature = LaunchEventSignature(
            eventClass: kCoreEventClass,
            eventID: kAEReopenApplication,
            isLoginItemLaunch: true
        )
        #expect(LaunchReason(signature: signature) == .manual)
    }

    @Test func appleEventDescriptorWithLoginParameterIsLoginItem() {
        let event = makeOpenApplicationEvent(loginItem: true)
        #expect(LaunchReason.from(appleEvent: event) == .loginItem)
    }

    @Test func appleEventDescriptorWithoutLoginParameterIsManual() {
        let event = makeOpenApplicationEvent(loginItem: nil)
        #expect(LaunchReason.from(appleEvent: event) == .manual)
    }

    private func makeOpenApplicationEvent(loginItem: Bool?) -> NSAppleEventDescriptor {
        let event = NSAppleEventDescriptor(
            eventClass: AEEventClass(kCoreEventClass),
            eventID: AEEventID(kAEOpenApplication),
            targetDescriptor: NSAppleEventDescriptor(processIdentifier: getpid()),
            returnID: AEReturnID(kAutoGenerateReturnID),
            transactionID: AETransactionID(kAnyTransactionID)
        )
        if let loginItem {
            event.setParam(
                NSAppleEventDescriptor(boolean: loginItem),
                forKeyword: keyAELaunchedAsLogInItem
            )
        }
        return event
    }
}
