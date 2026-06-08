import AppKit
import QuartzCore

final class VisionGazeSource: GazeSource {
    private var camera: CameraCapture!
    private var tracker: FaceTracker!

    private let lock = NSLock()
    private var smoothedOffset: CGPoint?
    private var lastReadingTime: CFTimeInterval = 0
    private var lastOpenness: CGFloat = 0
    private var lastFaceCount: Int = 0
    private var lastFrameTime: CFTimeInterval = 0

    // Heuristic gain used when no calibration transform is set.
    private let xGain: CGFloat = 4.5
    private let yGain: CGFloat = 6.0
    // Exponential smoothing factor on raw offset (0..1, higher = snappier).
    private let smoothing: CGFloat = 0.25
    // After this many seconds without a face, gaze is considered stale.
    // We do NOT fall back to mouse position — currentGaze returns nil and
    // callers stop reacting until eyes are visible again.
    private let staleAfter: CFTimeInterval = 1.5

    // Set by Calibrator after a successful fit. When non-nil, currentGaze
    // uses this transform instead of the heuristic mapping.
    var transform: AffineGazeTransform?

    /// Multi-subscriber preview broadcast. The status-bar popover and the
    /// onboarding window both want to render live frames; a single closure
    /// would let the second one to register clobber the first.
    private var previewSubscribers: [UUID: (PreviewFrame) -> Void] = [:]
    private let previewLock = NSLock()

    func subscribePreview(_ callback: @escaping (PreviewFrame) -> Void) -> UUID {
        let token = UUID()
        previewLock.lock()
        previewSubscribers[token] = callback
        previewLock.unlock()
        return token
    }

    func unsubscribePreview(_ token: UUID) {
        previewLock.lock()
        previewSubscribers.removeValue(forKey: token)
        previewLock.unlock()
    }

    private var broadcastCount: Int = 0
    private func broadcastPreview(_ frame: PreviewFrame) {
        previewLock.lock()
        let subs = Array(previewSubscribers.values)
        previewLock.unlock()
        broadcastCount &+= 1
        if broadcastCount == 1 || broadcastCount % 60 == 0 {
            NSLog("VisionGazeSource: broadcast frame #%d to %d subscriber(s)",
                  broadcastCount, subs.count)
        }
        for sub in subs { sub(frame) }
    }

    init() {
        tracker = FaceTracker(
            onReading: { [weak self] reading in
                self?.update(with: reading)
            },
            onFrameStats: { [weak self] stats in
                self?.update(stats: stats)
            }
        )
        tracker.onPreview = { [weak self] frame in
            self?.broadcastPreview(frame)
        }
        camera = CameraCapture { [weak self] pixelBuffer in
            self?.tracker.process(pixelBuffer)
        }
        // Capture is gated on the trackingEnabled master toggle — the
        // app delegate calls startCapture()/stopCapture() in response to
        // it. Don't start the session here, otherwise the camera light
        // is on at launch even when tracking is disabled.
    }

    /// Powers on the capture device. Called when the user enables the
    /// master tracking toggle.
    func startCapture() {
        NSLog("VisionGazeSource: startCapture")
        camera.start()
    }

    /// Powers off the capture device and clears any cached gaze state so
    /// callers see "no signal" immediately after disabling tracking.
    func stopCapture() {
        NSLog("VisionGazeSource: stopCapture")
        camera.stop()
        lock.lock()
        smoothedOffset = nil
        lastReadingTime = 0
        lastOpenness = 0
        lastFaceCount = 0
        lastFrameTime = 0
        lock.unlock()
    }

    func currentGaze() -> CGPoint? {
        guard let offset = freshOffset(), let screen = NSScreen.main else {
            return nil
        }
        let frame = screen.frame
        let mapped = transform?.apply(offset) ?? heuristicMap(offset: offset, frame: frame)
        return CGPoint(
            x: min(max(mapped.x, frame.minX), frame.maxX),
            y: min(max(mapped.y, frame.minY), frame.maxY)
        )
    }

    /// Smoothed raw pupil offset. Used by the Calibrator to collect samples.
    /// Returns nil when no recent face reading is available.
    func currentRawOffset() -> CGPoint? {
        return freshOffset()
    }

    /// Eye aspect ratio (open ~0.3, closed < 0.18). Returns nil when no
    /// recent reading is available (treat as eyes closed / face missing).
    func currentEyeOpenness() -> CGFloat? {
        lock.lock()
        defer { lock.unlock() }
        let age = CACurrentMediaTime() - lastReadingTime
        return age < staleAfter ? lastOpenness : nil
    }

    /// Most recent face count from the tracker. Updated per frame even
    /// when no usable face is found, so this is fresher than the gaze.
    func currentFaceCount() -> Int {
        lock.lock()
        defer { lock.unlock() }
        let age = CACurrentMediaTime() - lastFrameTime
        return age < staleAfter ? lastFaceCount : 0
    }

    /// Hot-swap the underlying capture device. Routes to CameraCapture.
    func switchCamera(uniqueID: String?) {
        camera.switchTo(uniqueID: uniqueID)
    }

    /// True when the capture session has produced a frame in the last
    /// second. Used by the camera-picker dot to flag offline state.
    func isCameraStreaming() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard lastFrameTime > 0 else { return false }
        return CACurrentMediaTime() - lastFrameTime < 1.0
    }

    private func freshOffset() -> CGPoint? {
        lock.lock()
        defer { lock.unlock() }
        guard let value = smoothedOffset else { return nil }
        let age = CACurrentMediaTime() - lastReadingTime
        return age < staleAfter ? value : nil
    }

    private func heuristicMap(offset: CGPoint, frame: CGRect) -> CGPoint {
        let center = CGPoint(x: frame.midX, y: frame.midY)
        // Front camera is mirrored, so a pupil shift to image-right means
        // the user is looking to their own left. Flip x to map to screen.
        let dx = -offset.x * frame.width * xGain
        // Vision uses bottom-left origin; pupil up = looking up.
        let dy = offset.y * frame.height * yGain
        return CGPoint(x: center.x + dx, y: center.y + dy)
    }

    private func update(with reading: GazeReading) {
        lock.lock()
        if let prev = smoothedOffset {
            smoothedOffset = CGPoint(
                x: prev.x + (reading.offset.x - prev.x) * smoothing,
                y: prev.y + (reading.offset.y - prev.y) * smoothing
            )
        } else {
            smoothedOffset = reading.offset
        }
        lastOpenness = reading.eyeOpenness
        lastReadingTime = CACurrentMediaTime()
        lock.unlock()
    }

    private func update(stats: FrameStats) {
        lock.lock()
        lastFaceCount = stats.faceCount
        lastFrameTime = CACurrentMediaTime()
        lock.unlock()
    }
}
