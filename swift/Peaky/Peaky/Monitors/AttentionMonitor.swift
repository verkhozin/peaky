import AppKit
import QuartzCore

/// Detects when the user has stopped paying attention to the screen
/// (eyes closed, looked away, or face left the camera frame) and toggles
/// media playback accordingly. Polled from the main poll loop.
final class AttentionMonitor {
    enum State {
        case attending
        case awayPlayingPaused
    }

    private(set) var state: State = .attending

    /// Sustained sub-threshold duration before we consider the user gone.
    private var leaveDelay: CFTimeInterval { AppSettings.shared.lookAwayLeaveDelay }
    /// Sustained above-threshold duration before we consider them back.
    /// Short, because returning quickly should resume right away.
    private var returnDelay: CFTimeInterval { AppSettings.shared.lookAwayReturnDelay }
    /// EAR below this means the eyes are closed.
    private let closedThreshold: CGFloat = 0.20

    private var awaySince: CFTimeInterval?
    private var presentSince: CFTimeInterval?

    func tick() {
        guard AppSettings.shared.lookAwayEnabled else {
            // If we're disabled mid-pause, leave playback as-is — flipping
            // back to .attending here would emit a spurious "play" event.
            state = .attending
            awaySince = nil
            presentSince = nil
            return
        }
        guard let vision = GazeProvider.shared.visionSource else { return }

        let openness = vision.currentEyeOpenness()
        let attending: Bool
        if let openness {
            attending = openness >= closedThreshold
        } else {
            attending = false
        }

        let now = CACurrentMediaTime()

        if attending {
            awaySince = nil
            if presentSince == nil { presentSince = now }
            if state == .awayPlayingPaused, now - (presentSince ?? now) >= returnDelay {
                state = .attending
                postMediaKey(MediaKey.play)
                NSLog("AttentionMonitor: returned — sending play")
            }
        } else {
            presentSince = nil
            if awaySince == nil { awaySince = now }
            if state == .attending, now - (awaySince ?? now) >= leaveDelay {
                state = .awayPlayingPaused
                postMediaKey(MediaKey.play)
                NSLog("AttentionMonitor: looked away — sending pause")
            }
        }
    }
}
