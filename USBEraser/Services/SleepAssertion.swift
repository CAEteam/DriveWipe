import Foundation
import IOKit.pwr_mgt

/// Keeps the Mac from idle-sleeping while it exists.
final class SleepAssertion {
    private var assertionID: IOPMAssertionID = 0
    private var isActive = false

    init(reason: String) {
        isActive = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason as CFString,
            &assertionID
        ) == kIOReturnSuccess
    }

    func release() {
        guard isActive else { return }
        IOPMAssertionRelease(assertionID)
        isActive = false
    }

    deinit { release() }
}
