import AppKit

protocol GazeSource {
    /// Current gaze point in screen coordinates (NSEvent style, bottom-left
    /// origin). Returns nil when no real gaze data is available — callers
    /// should treat this as "no signal" and skip whatever they were going
    /// to do, NOT fall back to the mouse cursor.
    func currentGaze() -> CGPoint?
}

final class GazeProvider {
    static let shared = GazeProvider(source: VisionGazeSource())

    let source: GazeSource

    init(source: GazeSource) {
        self.source = source
    }

    var visionSource: VisionGazeSource? {
        source as? VisionGazeSource
    }

    func currentGaze() -> CGPoint? {
        source.currentGaze()
    }
}
