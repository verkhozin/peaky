import AppKit
import QuartzCore

/// Watches the camera for a second face appearing in the frame. When
/// someone is peeking at the screen for more than `peekDelay`, the
/// overlay enters privacy mode (full-screen blackout + warning text).
final class PrivacyMonitor {
    private(set) var isPeeking = false

    private var twoFaceSince: CFTimeInterval?
    private var oneFaceSince: CFTimeInterval?

    /// Returns true on the tick where the peek state flips, so the caller
    /// can refresh the overlay UI.
    @discardableResult
    func tick() -> Bool {
        guard AppSettings.shared.privacyEnabled else {
            if isPeeking {
                isPeeking = false
                twoFaceSince = nil
                oneFaceSince = nil
                return true
            }
            return false
        }
        guard let vision = GazeProvider.shared.visionSource else { return false }
        let now = CACurrentMediaTime()
        let count = vision.currentFaceCount()
        let peekDelay = AppSettings.shared.privacyDetectDelay
        let clearDelay = AppSettings.shared.privacyClearDelay

        if count >= 2 {
            oneFaceSince = nil
            if twoFaceSince == nil { twoFaceSince = now }
            if !isPeeking, now - (twoFaceSince ?? now) >= peekDelay {
                isPeeking = true
                NSLog("PrivacyMonitor: peek detected (faces=%d)", count)
                return true
            }
        } else {
            twoFaceSince = nil
            if oneFaceSince == nil { oneFaceSince = now }
            if isPeeking, now - (oneFaceSince ?? now) >= clearDelay {
                isPeeking = false
                NSLog("PrivacyMonitor: peek cleared")
                return true
            }
        }
        return false
    }
}
