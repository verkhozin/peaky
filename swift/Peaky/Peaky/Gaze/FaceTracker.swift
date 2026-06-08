import Vision
import CoreGraphics
import QuartzCore

struct GazeReading {
    // Pupil offset relative to the eye center, normalized by eye width.
    // Negative x = pupils shifted toward image-left, positive = image-right.
    // The image is mirrored for a front-facing camera, so the caller is
    // responsible for flipping x when mapping to screen coordinates.
    let offset: CGPoint
    // Eye Aspect Ratio average across both eyes. Open ~0.30, closed < ~0.18.
    let eyeOpenness: CGFloat
}

struct FrameStats {
    let faceCount: Int
}

struct PreviewFrame {
    let pixelBuffer: CVPixelBuffer
    let face: VNFaceObservation?
    let orientation: CGImagePropertyOrientation
}

final class FaceTracker {
    private let onReading: (GazeReading) -> Void
    private let onFrameStats: ((FrameStats) -> Void)?
    var onPreview: ((PreviewFrame) -> Void)?
    private let sequenceHandler = VNSequenceRequestHandler()
    private var lastLogTime: CFTimeInterval = 0

    // Camera frame orientation passed into Vision. Override at runtime via
    // GAZE_ORIENTATION=up|down|left|right|upMirrored|downMirrored|leftMirrored|rightMirrored
    private let orientation: CGImagePropertyOrientation = {
        let raw = ProcessInfo.processInfo.environment["GAZE_ORIENTATION"] ?? "up"
        switch raw {
        case "up": return .up
        case "down": return .down
        case "left": return .left
        case "right": return .right
        case "upMirrored": return .upMirrored
        case "downMirrored": return .downMirrored
        case "leftMirrored": return .leftMirrored
        case "rightMirrored": return .rightMirrored
        default: return .up
        }
    }()

    init(
        onReading: @escaping (GazeReading) -> Void,
        onFrameStats: ((FrameStats) -> Void)? = nil
    ) {
        self.onReading = onReading
        self.onFrameStats = onFrameStats
        NSLog("FaceTracker orientation=%@", String(describing: orientation))
    }

    func process(_ pixelBuffer: CVPixelBuffer) {
        let request = VNDetectFaceLandmarksRequest { [weak self] req, _ in
            self?.handle(request: req, pixelBuffer: pixelBuffer)
        }
        do {
            try sequenceHandler.perform([request], on: pixelBuffer, orientation: orientation)
        } catch {
            NSLog("FaceTracker perform error: %@", "\(error)")
        }
    }

    private func handle(request: VNRequest, pixelBuffer: CVPixelBuffer) {
        let faces = (request.results as? [VNFaceObservation]) ?? []
        let faceCount = faces.count
        onFrameStats?(FrameStats(faceCount: faceCount))
        onPreview?(PreviewFrame(
            pixelBuffer: pixelBuffer,
            face: faces.first,
            orientation: orientation
        ))

        guard
            let face = faces.first,
            let landmarks = face.landmarks,
            let leftEye = landmarks.leftEye,
            let rightEye = landmarks.rightEye,
            let leftPupilP = landmarks.leftPupil?.normalizedPoints.first,
            let rightPupilP = landmarks.rightPupil?.normalizedPoints.first
        else {
            let now = CACurrentMediaTime()
            if now - lastLogTime >= 1.0 {
                NSLog("FaceTracker no usable face (faces=%d)", faceCount)
                lastLogTime = now
            }
            return
        }

        let leftCenter = centroid(of: leftEye.normalizedPoints)
        let rightCenter = centroid(of: rightEye.normalizedPoints)
        let leftWidth = bbox(of: leftEye.normalizedPoints).width
        let rightWidth = bbox(of: rightEye.normalizedPoints).width

        let leftOffset = CGPoint(
            x: (leftPupilP.x - leftCenter.x) / max(leftWidth, 0.0001),
            y: (leftPupilP.y - leftCenter.y) / max(leftWidth, 0.0001)
        )
        let rightOffset = CGPoint(
            x: (rightPupilP.x - rightCenter.x) / max(rightWidth, 0.0001),
            y: (rightPupilP.y - rightCenter.y) / max(rightWidth, 0.0001)
        )

        let avg = CGPoint(
            x: (leftOffset.x + rightOffset.x) / 2,
            y: (leftOffset.y + rightOffset.y) / 2
        )

        let leftEAR = eyeAspectRatio(leftEye.normalizedPoints)
        let rightEAR = eyeAspectRatio(rightEye.normalizedPoints)
        let openness = (leftEAR + rightEAR) / 2

        onReading(GazeReading(
            offset: avg,
            eyeOpenness: openness
        ))
    }

    /// Eye aspect ratio: vertical span / horizontal span. Open eye ~0.3,
    /// closed < 0.18. Vision returns variable point counts per eye, so we
    /// just use the bounding box dimensions — close enough for blink detect.
    private func eyeAspectRatio(_ points: [CGPoint]) -> CGFloat {
        let box = bbox(of: points)
        guard box.width > 0.0001 else { return 0 }
        return box.height / box.width
    }

    private func centroid(of points: [CGPoint]) -> CGPoint {
        guard !points.isEmpty else { return .zero }
        let sum = points.reduce(CGPoint.zero) {
            CGPoint(x: $0.x + $1.x, y: $0.y + $1.y)
        }
        return CGPoint(
            x: sum.x / CGFloat(points.count),
            y: sum.y / CGFloat(points.count)
        )
    }

    private func bbox(of points: [CGPoint]) -> CGRect {
        guard let first = points.first else { return .zero }
        var minX = first.x, maxX = first.x
        var minY = first.y, maxY = first.y
        for p in points {
            minX = min(minX, p.x); maxX = max(maxX, p.x)
            minY = min(minY, p.y); maxY = max(maxY, p.y)
        }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}
