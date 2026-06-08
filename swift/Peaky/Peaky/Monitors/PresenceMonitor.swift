import AppKit
import QuartzCore

/// Detects long-term absence: the user walked away from the Mac (or closed
/// their eyes / turned away for a sustained period). Drives the visual
/// "wilt" overlay that desaturates and dims the screen until they return.
///
/// This intentionally uses a longer threshold than `AttentionMonitor`:
/// a glance away pauses the music, but the screen only wilts after a few
/// seconds of real absence so brief blinks and head turns don't trigger it.
final class PresenceMonitor {
    private(set) var isAbsent = false

    /// Sustained presence before the screen blooms back. Short, because
    /// returning should feel instant.
    private let returnDelay: CFTimeInterval = 0.25
    private let closedThreshold: CGFloat = 0.20

    private var awaySince: CFTimeInterval?
    private var presentSince: CFTimeInterval?

    /// Returns true on the tick where presence flips, so the caller can
    /// trigger the wilt or bloom animation.
    @discardableResult
    func tick() -> Bool {
        guard AppSettings.shared.presenceEnabled else {
            if isAbsent {
                isAbsent = false
                awaySince = nil
                presentSince = nil
                return true
            }
            return false
        }
        guard let vision = GazeProvider.shared.visionSource else { return false }
        let now = CACurrentMediaTime()
        let absenceDelay = AppSettings.shared.presenceAbsenceDelay

        let openness = vision.currentEyeOpenness()
        let attending = (openness ?? 0) >= closedThreshold

        if attending {
            awaySince = nil
            if presentSince == nil { presentSince = now }
            if isAbsent, now - (presentSince ?? now) >= returnDelay {
                isAbsent = false
                NSLog("PresenceMonitor: returned (bloom)")
                return true
            }
        } else {
            presentSince = nil
            if awaySince == nil { awaySince = now }
            if !isAbsent, now - (awaySince ?? now) >= absenceDelay {
                isAbsent = true
                NSLog("PresenceMonitor: absent (wilt)")
                return true
            }
        }
        return false
    }
}
